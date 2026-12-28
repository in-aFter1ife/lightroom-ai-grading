#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Antigravity Lightroom Classic 本地控制 CLI
通过本地 JSON 文件队列与 AntigravityLR.lrplugin 通信，实现：
- 状态检测 (ping)
- 读取当前选中照片的 EXIF 与调色参数 (info)
- 创建虚拟副本保护原片 (virtual-copy)
- 创建开发快照 (snapshot)
- 应用调色参数，默认开启虚拟副本保护 (apply)
- 自动影调 / 自动白平衡 / 重置调色 (auto-tone / auto-wb / reset)
- 导出 JPEG 预览图供 Antigravity 视觉评估 (export)
- 切换照片 / 切换模块 / 探测 SDK 接口 (select / module / probe)
"""

import argparse
import json
import os
import sys
import time
import uuid
from pathlib import Path


def get_bridge_dir() -> Path:
    base = os.environ.get("LOCALAPPDATA") or os.environ.get("TEMP") or r"C:\Temp"
    d = Path(base) / "AntigravityLR"
    d.mkdir(parents=True, exist_ok=True)
    return d


def read_heartbeat() -> dict | None:
    hb_path = get_bridge_dir() / "heartbeat.json"
    if not hb_path.exists():
        return None
    try:
        return json.loads(hb_path.read_text(encoding="utf-8"))
    except Exception:
        return None


def send_command(command: str, params: dict | None = None, timeout: float = 30.0) -> dict:
    bridge_dir = get_bridge_dir()
    req_id = f"{int(time.time() * 1000)}_{uuid.uuid4().hex[:8]}"
    payload = {
        "id": req_id,
        "command": command,
        "params": params or {},
        "timestamp": time.time(),
    }

    cmd_path = bridge_dir / "cmd.json"
    tmp_path = bridge_dir / f"cmd_{req_id}.tmp"
    res_path = bridge_dir / f"res_{req_id}.json"

    # 若之前有未消费的残留命令，先等待一小段时间让插件消化
    wait_clear = time.time() + 3.0
    while cmd_path.exists() and time.time() < wait_clear:
        time.sleep(0.05)

    tmp_path.write_text(json.dumps(payload, ensure_ascii=False), encoding="utf-8")
    os.replace(tmp_path, cmd_path)

    deadline = time.time() + timeout
    while time.time() < deadline:
        if res_path.exists():
            # 等待写入完全稳定
            for _ in range(10):
                try:
                    raw = res_path.read_text(encoding="utf-8")
                    data = json.loads(raw)
                    try:
                        res_path.unlink(missing_ok=True)
                    except OSError:
                        pass
                    return data
                except (json.JSONDecodeError, PermissionError, OSError):
                    time.sleep(0.05)
        time.sleep(0.05)

    # 超时清理
    try:
        cmd_path.unlink(missing_ok=True)
    except OSError:
        pass

    hb = read_heartbeat()
    hint = "未检测到插件心跳，请确认 Lightroom Classic 已打开且已启用「Antigravity AI 调色桥接」插件。"
    if hb:
        age = int(time.time() - hb.get("timestamp", 0))
        hint = f"最后一次心跳距今 {age} 秒（LR {hb.get('lrVersion')}）。请确认 Lightroom 未卡在弹窗对话框，或通过「文件 → 增效工具额外功能 → Antigravity 桥接：重启监听服务」重启。"

    return {
        "id": req_id,
        "command": command,
        "ok": False,
        "error": f"命令执行超时 ({timeout}s)。{hint}",
    }


def load_settings_arg(settings_str: str | None, settings_file: str | None) -> dict:
    if settings_file:
        return json.loads(Path(settings_file).read_text(encoding="utf-8"))
    if settings_str:
        return json.loads(settings_str)
    raise ValueError("必须提供 --settings JSON 字符串或 --file JSON 文件路径。")


def main() -> int:
    # 保证 Windows 控制台 UTF-8 输出
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    if hasattr(sys.stderr, "reconfigure"):
        sys.stderr.reconfigure(encoding="utf-8")

    parser = argparse.ArgumentParser(description="Antigravity Lightroom Classic 控制 CLI")
    sub = parser.add_subparsers(dest="action", required=True)

    # ping
    sub.add_parser("ping", help="检测 Lightroom 插件连接状态")

    # info
    p_info = sub.add_parser("info", help="读取当前选中照片的元数据和调色参数")
    p_info.add_argument("--full", action="store_true", help="输出全部原始 DevelopSettings")

    # virtual-copy
    p_vc = sub.add_parser("virtual-copy", help="为当前选中照片创建虚拟副本并自动选中")
    p_vc.add_argument("--name", default=None, help="虚拟副本名称（默认带时间戳）")
    p_vc.add_argument("--no-switch", action="store_true", help="创建后不自动切换到修改照片模块")

    # snapshot
    p_snap = sub.add_parser("snapshot", help="为当前选中照片创建修改照片快照")
    p_snap.add_argument("--name", default=None, help="快照名称")

    # apply
    p_apply = sub.add_parser("apply", help="应用调色参数到当前选中照片")
    p_apply.add_argument("--settings", help="JSON 格式调色参数对象")
    p_apply.add_argument("--file", help="包含调色参数 JSON 的文件路径")
    p_apply.add_argument("--history", default="Antigravity AI 调色", help="历史记录步骤名称")
    p_apply.add_argument("--mode", choices=["auto", "controller"], default="auto", help="应用方式")
    p_apply.add_argument("--allow-original", action="store_true", help="允许直接修改原片（默认仅允许修改虚拟副本）")
    p_apply.add_argument("--no-switch", action="store_true", help="不自动切换到修改照片模块")

    # reset
    p_reset = sub.add_parser("reset", help="重置当前照片的调色参数")
    p_reset.add_argument("--param", default=None, help="仅重置单个参数名（省略则全部重置）")
    p_reset.add_argument("--allow-original", action="store_true", help="允许直接重置原片")

    # auto-tone
    p_at = sub.add_parser("auto-tone", help="执行 Lightroom 自动影调")
    p_at.add_argument("--allow-original", action="store_true", help="允许直接操作原片")

    # auto-wb
    p_awb = sub.add_parser("auto-wb", help="执行 Lightroom 自动白平衡")
    p_awb.add_argument("--allow-original", action="store_true", help="允许直接操作原片")

    # ai-denoise
    p_dn = sub.add_parser("ai-denoise", help="调用 Lightroom 原生 AI 降噪（LR 14.5+ 自动生效，旧版返回明确提示）")
    p_dn.add_argument("--amount", type=int, default=45, help="AI 降噪强度 1~100（默认 45）")
    p_dn.add_argument("--disable", action="store_true", help="关闭 AI 降噪")
    p_dn.add_argument("--allow-original", action="store_true", help="允许直接操作原片")

    # export
    p_exp = sub.add_parser("export", help="导出当前照片的 JPEG 预览图")
    p_exp.add_argument("--tag", default=None, help="输出文件名标签（不含扩展名）")
    p_exp.add_argument("--max-size", type=int, default=1600, help="长边最大像素（默认 1600）")
    p_exp.add_argument("--quality", type=float, default=0.85, help="JPEG 质量 0.1~1.0（默认 0.85）")
    p_exp.add_argument("--output-dir", default=None, help="自定义输出目录（建议纯 ASCII 路径）")
    p_exp.add_argument("--timeout", type=float, default=90.0, help="导出超时秒数（默认 90）")

    # select
    p_sel = sub.add_parser("select", help="按 localIdentifier 切换选中照片")
    p_sel.add_argument("local_id", type=int, help="照片的 localIdentifier")

    # module
    p_mod = sub.add_parser("module", help="切换 Lightroom 模块")
    p_mod.add_argument("name", choices=["library", "develop", "map", "book", "slideshow", "print", "web"])

    # probe
    sub.add_parser("probe", help="探测当前 Lightroom 版本的 SDK 方法与参数键")

    # heartbeat
    sub.add_parser("heartbeat", help="仅查看本地心跳文件（不发命令）")

    args = parser.parse_args()

    if args.action == "heartbeat":
        hb = read_heartbeat()
        print(json.dumps({"ok": hb is not None, "heartbeat": hb}, ensure_ascii=False, indent=2))
        return 0 if hb else 1

    if args.action == "ping":
        res = send_command("ping", timeout=10.0)
    elif args.action == "info":
        res = send_command("get_photo_info", {"full": args.full})
    elif args.action == "virtual-copy":
        res = send_command("create_virtual_copy", {
            "copyName": args.name,
            "switchToDevelop": not args.no_switch,
        })
    elif args.action == "snapshot":
        res = send_command("create_snapshot", {"name": args.name})
    elif args.action == "apply":
        settings = load_settings_arg(args.settings, args.file)
        res = send_command("apply_settings", {
            "settings": settings,
            "historyName": args.history,
            "mode": args.mode,
            "requireVirtualCopy": not args.allow_original,
            "switchToDevelop": not args.no_switch,
        })
    elif args.action == "reset":
        res = send_command("reset_develop", {
            "param": args.param,
            "requireVirtualCopy": not args.allow_original,
        })
    elif args.action == "auto-tone":
        res = send_command("auto_tone", {
            "requireVirtualCopy": not args.allow_original,
        })
    elif args.action == "auto-wb":
        res = send_command("auto_wb", {
            "requireVirtualCopy": not args.allow_original,
        })
    elif args.action == "ai-denoise":
        res = send_command("ai_denoise", {
            "enabled": not args.disable,
            "amount": max(1, min(100, args.amount)),
            "requireVirtualCopy": not args.allow_original,
        }, timeout=60.0)
    elif args.action == "export":
        res = send_command("export_preview", {
            "tag": args.tag,
            "maxSize": args.max_size,
            "quality": args.quality,
            "outputDir": args.output_dir,
        }, timeout=args.timeout)
    elif args.action == "select":
        res = send_command("select_photo_by_id", {"localIdentifier": args.local_id})
    elif args.action == "module":
        res = send_command("switch_module", {"module": args.name})
    elif args.action == "probe":
        res = send_command("probe_sdk")
    else:
        raise ValueError(f"未知操作: {args.action}")

    print(json.dumps(res, ensure_ascii=False, indent=2))
    return 0 if res.get("ok") else 1


if __name__ == "__main__":
    sys.exit(main())

"""日期：2026-11-29；验证 iOS 启动证据，不将缺失系统日志误判成应用故障。"""
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from PIL import Image, ImageDraw

from ios_startup import capture_launch_evidence


class IosStartupEvidenceTests(unittest.TestCase):
    # 日期：2026-11-29；实际应用画面和存活进程有效时，应保留未捕获日志标记而继续功能验收。
    def test_missing_log_markers_are_reported_not_misclassified(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            screenshot = root / "screen.png"
            log = root / "runtime.log"
            log.write_text("system logger header only", encoding="utf-8")
            image = Image.new("RGB", (320, 640), "white")
            ImageDraw.Draw(image).rectangle((0, 0, 320, 50), fill="navy")
            ImageDraw.Draw(image).rectangle((40, 100, 280, 500), fill="green")
            image.save(screenshot)

            class LogFile:
                # 日期：2026-11-29；模拟启动日志已刷新，供采证器读取。
                def flush(self):
                    return None

            # 日期：2026-11-29；模拟系统调用并确认进程检查参数。
            def command(*args):
                if args[0] == "xcrun":
                    return None
                self.assertEqual(args[:3], ("kill", "-0", "123"))

            with patch("ios_startup.time.sleep") as sleep:
                evidence = capture_launch_evidence(
                    command, "simulator", 123, LogFile(), log, screenshot
                )
            sleep.assert_called_once_with(20)
            self.assertTrue(evidence["nonBlankScreenshot"])
            self.assertFalse(any(evidence["startupLogMarkersObserved"].values()))

    # 日期：2026-11-29；非空截图门槛失败时不能进入后续真机界面/传输验收。
    def test_blank_screenshot_is_rejected(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            screenshot = root / "screen.png"
            Image.new("RGB", (320, 640), "white").save(screenshot)
            log = root / "runtime.log"
            log.write_text("", encoding="utf-8")

            class LogFile:
                # 日期：2026-11-29；模拟启动日志已刷新，供采证器读取。
                def flush(self):
                    return None

            # 日期：2026-11-29；模拟截图已取得，单独检查空白画面的拒绝行为。
            def command(*args):
                return None

            with patch("ios_startup.time.sleep"):
                with self.assertRaisesRegex(RuntimeError, "blank"):
                    capture_launch_evidence(
                        command, "simulator", 123, LogFile(), log, screenshot
                    )

    # 日期：2026-11-29；进程检查失败时不得继续将截图记为有效启动证据。
    def test_dead_process_stops_before_screenshot(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            screenshot = root / "screen.png"
            log = root / "runtime.log"
            log.write_text("", encoding="utf-8")

            class LogFile:
                # 日期：2026-11-29；模拟日志刷新接口。
                def flush(self):
                    return None

            # 日期：2026-11-29；模拟操作系统报告目标进程已经退出。
            def command(*args):
                raise RuntimeError("application process exited")

            with patch("ios_startup.time.sleep"):
                with self.assertRaisesRegex(RuntimeError, "process exited"):
                    capture_launch_evidence(
                        command, "simulator", 123, LogFile(), log, screenshot
                    )
            self.assertFalse(screenshot.exists())

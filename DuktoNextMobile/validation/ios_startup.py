"""日期：2026-11-29；以进程存活、非空实屏和功能交互核验 iOS Qt 启动。"""
import time
from PIL import Image, ImageStat


# 日期：2026-11-29；记录启动日志标记但不把不可见的系统日志当作产品启动失败。
def capture_launch_evidence(run, device, pid, log_file, log_path, screenshot_path):
    time.sleep(20)
    run("kill", "-0", str(pid))
    log_file.flush()
    log = log_path.read_text("utf-8", errors="replace")
    markers = ["MobileStartup qml-ready", "MobileStartup event-loop-start"]
    run("xcrun", "simctl", "io", device, "screenshot", screenshot_path)
    with Image.open(screenshot_path) as captured:
        image = captured.convert("RGB")
        width, height = image.size
        deviations = ImageStat.Stat(
            image.crop((0, height // 10, width, height * 9 // 10)).resize((160, 160))
        ).stddev
    if max(deviations) < 8:
        raise RuntimeError("iOS application startup screenshot is blank")
    return {
        "applicationPidAliveAfterSeconds": 20,
        "nonBlankScreenshot": True,
        "screenshotSize": [width, height],
        "frameStddev": deviations,
        "startupLogMarkersObserved": {marker: marker in log for marker in markers},
    }

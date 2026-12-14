import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Mặt đồng hồ BoldVN: giờ trắng và phút đỏ cỡ lớn xếp so le,
// thứ/ngày tiếng Việt góc trên trái, nhịp tim góc trên phải, số bước góc dưới trái.
// Thiết kế gốc dựng trên khung 300x300; mặt đen r=139 được phóng cho khít màn hình
// (viền xám ngoài là viền đồng hồ trong ảnh mô phỏng nên bỏ).
class BoldVNView extends WatchUi.WatchFace {

    private const DESIGN_C = 150;
    private const DESIGN_R = 139.0;

    private const COLOR_HOUR = 0xFFFFFF;
    private const COLOR_MIN = 0xFF5555;
    private const COLOR_DATE = 0x999999;
    private const COLOR_LABEL = 0xAAAAAA;
    private const COLOR_LABEL_DIM = 0x999999;
    private const COLOR_VALUE = 0xFFFFFF;
    private const COLOR_DIVIDER = 0x333333;

    // Letter-spacing -6 của thiết kế (x1.403): kéo chữ số giờ/phút sát nhau.
    // Làm trong code thay vì trong font để Connect IQ không cắt mép chữ số.
    private const TIME_TRACK = -8;

    private var _cx as Number = 195;
    private var _cy as Number = 195;
    private var _s as Float = 1.0;
    private var _sleeping as Boolean = false;

    private var _timeFont as Graphics.FontType = Graphics.FONT_NUMBER_HOT;
    private var _dateFont as Graphics.FontType = Graphics.FONT_XTINY;
    private var _labelFont as Graphics.FontType = Graphics.FONT_XTINY;
    private var _hrFont as Graphics.FontType = Graphics.FONT_SMALL;
    private var _stepFont as Graphics.FontType = Graphics.FONT_SMALL;

    private var _dayNames as Array<String> = [] as Array<String>;

    function initialize() {
        WatchFace.initialize();
    }

    function onLayout(dc as Dc) as Void {
        var w = dc.getWidth();
        _cx = w / 2;
        _cy = dc.getHeight() / 2;
        _s = (w / 2.0) / DESIGN_R;

        // Font Nunito dạng bitmap (sinh bằng tools/gen_fonts.py, cỡ cho màn 390x390).
        _timeFont = WatchUi.loadResource(Rez.Fonts.TimeFont) as Graphics.FontType;
        _dateFont = WatchUi.loadResource(Rez.Fonts.DateFont) as Graphics.FontType;
        _labelFont = WatchUi.loadResource(Rez.Fonts.LabelFont) as Graphics.FontType;
        _hrFont = WatchUi.loadResource(Rez.Fonts.HrFont) as Graphics.FontType;
        _stepFont = WatchUi.loadResource(Rez.Fonts.StepFont) as Graphics.FontType;

        // Tên thứ theo ngôn ngữ của đồng hồ (mặc định tiếng Việt).
        _dayNames = [
            WatchUi.loadResource(Rez.Strings.Day1), WatchUi.loadResource(Rez.Strings.Day2),
            WatchUi.loadResource(Rez.Strings.Day3), WatchUi.loadResource(Rez.Strings.Day4),
            WatchUi.loadResource(Rez.Strings.Day5), WatchUi.loadResource(Rez.Strings.Day6),
            WatchUi.loadResource(Rez.Strings.Day7)
        ] as Array<String>;
    }

    // Đổi toạ độ thiết kế sang pixel màn hình.
    private function px(x as Numeric) as Number {
        return (_cx + (x - DESIGN_C) * _s + 0.5).toNumber();
    }

    private function py(y as Numeric) as Number {
        return (_cy + (y - DESIGN_C) * _s + 0.5).toNumber();
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }

        var clock = System.getClockTime();

        if (_sleeping) {
            // Chế độ chờ AMOLED: chỉ vẽ giờ, tối màu, tránh lưu ảnh và tiết kiệm pin.
            drawTime(dc, clock, 0x7A7A7A, 0x7A2A2A);
            return;
        }

        drawDate(dc);
        drawTime(dc, clock, COLOR_HOUR, COLOR_MIN);
        drawHeartRate(dc);
        drawSteps(dc);
    }

    // "Thứ 2, 14/12" / "CN, 14/12" (tiếng Việt) hoặc "Mon, 14/12" (tiếng Anh).
    private function drawDate(dc as Dc) as Void {
        var info = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var dow = info.day_of_week as Number; // 1 = Chủ nhật
        var dayName = (_dayNames.size() == 7) ? _dayNames[dow - 1] : "";
        var text = dayName + ", " + info.day + "/" + info.month;

        dc.setColor(COLOR_DATE, Graphics.COLOR_TRANSPARENT);
        drawBaseline(dc, px(65), py(70), _dateFont, text, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Giờ (trắng) ở trên bên trái, phút (đỏ) ở dưới bên phải.
    private function drawTime(dc as Dc, clock as System.ClockTime, hourColor as Number, minColor as Number) as Void {
        var hour = clock.hour;
        if (!System.getDeviceSettings().is24Hour) {
            hour = hour % 12;
            if (hour == 0) {
                hour = 12;
            }
        }
        dc.setColor(hourColor, Graphics.COLOR_TRANSPARENT);
        drawTight(dc, px(48), py(151), hour.format("%02d"));
        dc.setColor(minColor, Graphics.COLOR_TRANSPARENT);
        drawTight(dc, px(130), py(231), clock.min.format("%02d"));
    }

    // Vẽ từng chữ số, mỗi chữ cách nhau (độ rộng chữ + TIME_TRACK).
    private function drawTight(dc as Dc, x as Number, baseY as Number, text as String) as Void {
        var chars = text.toCharArray();
        for (var i = 0; i < chars.size(); i++) {
            var c = chars[i].toString();
            drawBaseline(dc, x, baseY, _timeFont, c, Graphics.TEXT_JUSTIFY_LEFT);
            x += dc.getTextWidthInPixels(c, _timeFont) + TIME_TRACK;
        }
    }

    // Góc trên phải: vạch ngăn, nhãn "BPM", số nhịp tim.
    private function drawHeartRate(dc as Dc) as Void {
        dc.setColor(COLOR_DIVIDER, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth((2 * _s + 0.5).toNumber());
        dc.drawLine(px(175), py(95), px(238), py(95));
        dc.setPenWidth(1);

        dc.setColor(COLOR_LABEL, Graphics.COLOR_TRANSPARENT);
        drawBaseline(dc, px(189), py(119), _labelFont, "BPM", Graphics.TEXT_JUSTIFY_LEFT);

        var hr = getHeartRate();
        dc.setColor(COLOR_VALUE, Graphics.COLOR_TRANSPARENT);
        drawBaseline(dc, px(189), py(144), _hrFont, (hr != null) ? hr.toString() : "--",
                     Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Góc dưới trái: nhãn "STEPS", số bước.
    private function drawSteps(dc as Dc) as Void {
        dc.setColor(COLOR_LABEL_DIM, Graphics.COLOR_TRANSPARENT);
        drawBaseline(dc, px(65), py(203), _labelFont, "STEPS", Graphics.TEXT_JUSTIFY_LEFT);

        var steps = ActivityMonitor.getInfo().steps;
        dc.setColor(COLOR_VALUE, Graphics.COLOR_TRANSPARENT);
        drawBaseline(dc, px(65), py(226), _stepFont, (steps != null) ? steps.toString() : "--",
                     Graphics.TEXT_JUSTIFY_LEFT);
    }

    private function getHeartRate() as Number? {
        var info = Activity.getActivityInfo();
        if (info != null && info.currentHeartRate != null) {
            return info.currentHeartRate;
        }
        if (ActivityMonitor has :getHeartRateHistory) {
            var sample = ActivityMonitor.getHeartRateHistory(1, true).next();
            if (sample != null && sample.heartRate != ActivityMonitor.INVALID_HR_SAMPLE) {
                return sample.heartRate;
            }
        }
        return null;
    }

    // Vẽ chữ sao cho đường chân chữ nằm đúng tại y.
    private function drawBaseline(dc as Dc, x as Number, y as Number, font as Graphics.FontType,
                                  text as String, just as Number) as Void {
        dc.drawText(x, y - Graphics.getFontAscent(font), font, text, just);
    }

    function onShow() as Void {
    }

    function onHide() as Void {
    }

    function onExitSleep() as Void {
        _sleeping = false;
        WatchUi.requestUpdate();
    }

    function onEnterSleep() as Void {
        _sleeping = true;
        WatchUi.requestUpdate();
    }
}

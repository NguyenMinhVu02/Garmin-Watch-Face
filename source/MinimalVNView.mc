import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Mặt đồng hồ tối giản: thứ/ngày tiếng Việt,
// giờ trắng + phút xanh, nhịp tim và số bước.
// Giờ cỡ lớn, căn giữa màn hình; cỡ font giờ được tính để vừa khít màn tròn 390
// mà vẫn chừa ~12px tới viền (xem tools/gen_fonts.py).
class MinimalVNView extends WatchUi.WatchFace {

    private const DESIGN_C = 150;     // tâm khung thiết kế
    private const DESIGN_R = 139.0;   // bán kính mặt đen trong thiết kế

    private const COLOR_ACCENT = 0x00CBE8;
    private const COLOR_DATE = 0xBCBCBC;
    private const COLOR_HOUR = 0xFFFFFF;
    private const COLOR_VALUE = 0xE2E2E2;

    private var _cx as Number = 195;
    private var _cy as Number = 195;
    private var _s as Float = 1.0;
    private var _sleeping as Boolean = false;

    private var _timeFont as Graphics.FontType = Graphics.FONT_NUMBER_HOT;
    private var _dateFont as Graphics.FontType = Graphics.FONT_SMALL;
    private var _dataFont as Graphics.FontType = Graphics.FONT_SMALL;

    private var _heart as WatchUi.BitmapResource?;
    private var _steps as WatchUi.BitmapResource?;
    private var _dayNames as Array<String> = [] as Array<String>;

    // Chiều cao chữ số của font số liệu (xem nunito_data.fnt), để căn icon.
    private const DATA_DIGIT_H = 24;
    // Chiều cao chữ số giờ (nunito_time.fnt) và khoảng cách giữa các hàng, px trên màn 390.
    private const TIME_DIGIT_H = 98;
    private const ROW_GAP = 28;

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
        _dataFont = WatchUi.loadResource(Rez.Fonts.DataFont) as Graphics.FontType;

        _heart = WatchUi.loadResource(Rez.Drawables.HeartIcon) as WatchUi.BitmapResource;
        _steps = WatchUi.loadResource(Rez.Drawables.StepsIcon) as WatchUi.BitmapResource;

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

    private function sz(v as Numeric) as Number {
        return (v * _s + 0.5).toNumber();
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
            drawTime(dc, clock, 0x8A8A8A, 0x006A78);
            return;
        }

        var actInfo = ActivityMonitor.getInfo();
        drawDate(dc);
        drawTime(dc, clock, COLOR_HOUR, COLOR_ACCENT);
        drawStats(dc, actInfo);
    }

    // "Thứ 2, 14/12" / "CN, 14/12" (tiếng Việt) hoặc "Mon, 14/12" (tiếng Anh).
    private function drawDate(dc as Dc) as Void {
        var info = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var dow = info.day_of_week as Number; // 1 = Chủ nhật
        var dayName = (_dayNames.size() == 7) ? _dayNames[dow - 1] : "";
        var text = dayName + ", " + info.day + "/" + info.month;

        dc.setColor(COLOR_DATE, Graphics.COLOR_TRANSPARENT);
        // Chân chữ ngày cách đỉnh chữ số giờ một khoảng ROW_GAP.
        drawBaseline(dc, _cx, _cy - TIME_DIGIT_H / 2 - ROW_GAP, _dateFont, text, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // Giờ trắng, phút xanh, căn giữa cả cụm.
    private function drawTime(dc as Dc, clock as System.ClockTime, hourColor as Number, minColor as Number) as Void {
        var hour = clock.hour;
        if (!System.getDeviceSettings().is24Hour) {
            hour = hour % 12;
            if (hour == 0) {
                hour = 12;
            }
        }
        var hourStr = hour.format("%02d") + ":";
        var minStr = clock.min.format("%02d");

        var wH = dc.getTextWidthInPixels(hourStr, _timeFont);
        var wM = dc.getTextWidthInPixels(minStr, _timeFont);
        var x = _cx - (wH + wM) / 2;
        // Chữ số giờ căn đúng tâm màn hình theo chiều dọc.
        var y = _cy + TIME_DIGIT_H / 2;

        dc.setColor(hourColor, Graphics.COLOR_TRANSPARENT);
        drawBaseline(dc, x, y, _timeFont, hourStr, Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(minColor, Graphics.COLOR_TRANSPARENT);
        drawBaseline(dc, x + wH, y, _timeFont, minStr, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Vẽ chữ sao cho đường chân chữ nằm đúng tại y.
    private function drawBaseline(dc as Dc, x as Number, y as Number, font as Graphics.FontType,
                                  text as String, just as Number) as Void {
        dc.drawText(x, y - Graphics.getFontAscent(font), font, text, just);
    }

    // Hàng dưới: [tim] nhịp tim    [bước chân] số bước - cả cụm căn giữa màn hình.
    private function drawStats(dc as Dc, info as ActivityMonitor.Info) as Void {
        var hr = getHeartRate();
        var hrText = (hr != null) ? hr.toString() : "--";
        var steps = info.steps;
        var stepText = (steps != null) ? steps.toString() : "--";

        var iconGap = sz(7);    // khoảng giữa icon và số
        var groupGap = sz(30);  // khoảng giữa nhóm tim và nhóm bước
        var hrW = iconWidth(_heart) + iconGap + dc.getTextWidthInPixels(hrText, _dataFont);
        var stW = iconWidth(_steps) + iconGap + dc.getTextWidthInPixels(stepText, _dataFont);

        var x = _cx - (hrW + groupGap + stW) / 2;
        // Đỉnh chữ số hàng dưới cách chân chữ số giờ một khoảng ROW_GAP.
        var baseY = _cy + TIME_DIGIT_H / 2 + ROW_GAP + DATA_DIGIT_H;
        x = drawStat(dc, _heart, hrText, x, baseY, iconGap);
        drawStat(dc, _steps, stepText, x + groupGap, baseY, iconGap);
    }

    private function iconWidth(bmp as WatchUi.BitmapResource?) as Number {
        return (bmp != null) ? bmp.getWidth() : 0;
    }

    // Vẽ icon (căn giữa theo chiều cao chữ số) rồi tới số; trả về x kết thúc.
    private function drawStat(dc as Dc, bmp as WatchUi.BitmapResource?, text as String,
                              x as Number, baseY as Number, iconGap as Number) as Number {
        if (bmp != null) {
            var midY = baseY - DATA_DIGIT_H / 2;
            dc.drawBitmap(x, midY - bmp.getHeight() / 2, bmp);
            x += bmp.getWidth() + iconGap;
        }
        dc.setColor(COLOR_VALUE, Graphics.COLOR_TRANSPARENT);
        drawBaseline(dc, x, baseY, _dataFont, text, Graphics.TEXT_JUSTIFY_LEFT);
        return x + dc.getTextWidthInPixels(text, _dataFont);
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

package com.py.utils;

import java.time.DayOfWeek;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Authoritative NSE/BSE/MCX trading schedule & official holiday calendar (IST).
 * Prevents weekend/holiday simulation drift and auto-execution when Indian exchanges are closed.
 */
public final class IndianMarketHours {

    public static final ZoneId IST = ZoneId.of("Asia/Kolkata");

    private static final LocalTime NSE_OPEN = LocalTime.of(9, 15);
    private static final LocalTime NSE_CLOSE = LocalTime.of(15, 30);

    private static final LocalTime MCX_OPEN = LocalTime.of(9, 0);
    private static final LocalTime MCX_CLOSE = LocalTime.of(23, 30);

    private static final Map<LocalDate, String> EXCHANGE_HOLIDAYS = Map.ofEntries(
            // 2025 NSE/BSE/MCX Holidays
            Map.entry(LocalDate.of(2025, 2, 26), "Mahashivratri"),
            Map.entry(LocalDate.of(2025, 3, 14), "Holi"),
            Map.entry(LocalDate.of(2025, 3, 31), "Id-Ul-Fitr (Ramzan Id)"),
            Map.entry(LocalDate.of(2025, 4, 10), "Shri Mahavir Jayanti"),
            Map.entry(LocalDate.of(2025, 4, 14), "Dr. Baba Saheb Ambedkar Jayanti"),
            Map.entry(LocalDate.of(2025, 4, 18), "Good Friday"),
            Map.entry(LocalDate.of(2025, 5, 1), "Maharashtra Day"),
            Map.entry(LocalDate.of(2025, 8, 15), "Independence Day"),
            Map.entry(LocalDate.of(2025, 8, 27), "Ganesh Chaturthi"),
            Map.entry(LocalDate.of(2025, 10, 2), "Mahatma Gandhi Jayanti / Dussehra"),
            Map.entry(LocalDate.of(2025, 10, 21), "Diwali Laxmi Pujan"),
            Map.entry(LocalDate.of(2025, 10, 22), "Diwali Balipratipada"),
            Map.entry(LocalDate.of(2025, 11, 5), "Prakash Gurpurb Sri Guru Nanak Dev"),
            Map.entry(LocalDate.of(2025, 12, 25), "Christmas"),
            // 2026 NSE/BSE/MCX Holidays
            Map.entry(LocalDate.of(2026, 1, 26), "Republic Day"),
            Map.entry(LocalDate.of(2026, 3, 3), "Holi"),
            Map.entry(LocalDate.of(2026, 3, 26), "Shri Ram Navami"),
            Map.entry(LocalDate.of(2026, 3, 31), "Shri Mahavir Jayanti"),
            Map.entry(LocalDate.of(2026, 4, 3), "Good Friday"),
            Map.entry(LocalDate.of(2026, 4, 14), "Dr. Baba Saheb Ambedkar Jayanti"),
            Map.entry(LocalDate.of(2026, 5, 1), "Maharashtra Day"),
            Map.entry(LocalDate.of(2026, 5, 28), "Bakri Id"),
            Map.entry(LocalDate.of(2026, 6, 26), "Muharram"),
            Map.entry(LocalDate.of(2026, 9, 14), "Ganesh Chaturthi"),
            Map.entry(LocalDate.of(2026, 10, 2), "Mahatma Gandhi Jayanti"),
            Map.entry(LocalDate.of(2026, 10, 20), "Dussehra"),
            Map.entry(LocalDate.of(2026, 11, 10), "Diwali Balipratipada"),
            Map.entry(LocalDate.of(2026, 11, 24), "Prakash Gurpurb Sri Guru Nanak Dev"),
            Map.entry(LocalDate.of(2026, 12, 25), "Christmas"),
            // 2027 Major National Holidays
            Map.entry(LocalDate.of(2027, 1, 26), "Republic Day"),
            Map.entry(LocalDate.of(2027, 3, 26), "Good Friday"),
            Map.entry(LocalDate.of(2027, 4, 14), "Dr. Baba Saheb Ambedkar Jayanti"),
            Map.entry(LocalDate.of(2027, 5, 1), "Maharashtra Day"),
            Map.entry(LocalDate.of(2027, 8, 15), "Independence Day"),
            Map.entry(LocalDate.of(2027, 10, 2), "Mahatma Gandhi Jayanti"),
            Map.entry(LocalDate.of(2027, 12, 25), "Christmas")
    );

    private IndianMarketHours() {}

    public static ZonedDateTime nowIst() {
        return ZonedDateTime.now(IST);
    }

    public static boolean isWeekend(LocalDate date) {
        DayOfWeek dow = date.getDayOfWeek();
        return dow == DayOfWeek.SATURDAY || dow == DayOfWeek.SUNDAY;
    }

    public static String getHolidayName(LocalDate date) {
        return EXCHANGE_HOLIDAYS.get(date);
    }

    public static boolean isTradingDay(LocalDate date) {
        return !isWeekend(date) && !EXCHANGE_HOLIDAYS.containsKey(date);
    }

    public static boolean isNseOpenNow() {
        return isNseOpenAt(nowIst());
    }

    public static boolean isNseOpenAt(ZonedDateTime istTime) {
        if (!isTradingDay(istTime.toLocalDate())) return false;
        LocalTime t = istTime.toLocalTime();
        return !t.isBefore(NSE_OPEN) && !t.isAfter(NSE_CLOSE);
    }

    public static boolean isMcxOpenNow() {
        return isMcxOpenAt(nowIst());
    }

    public static boolean isMcxOpenAt(ZonedDateTime istTime) {
        if (!isTradingDay(istTime.toLocalDate())) return false;
        LocalTime t = istTime.toLocalTime();
        return !t.isBefore(MCX_OPEN) && !t.isAfter(MCX_CLOSE);
    }

    public static boolean isAnyMarketOpenNow() {
        ZonedDateTime now = nowIst();
        return isNseOpenAt(now) || isMcxOpenAt(now);
    }

    public static String getStatusLabel(ZonedDateTime now) {
        LocalDate d = now.toLocalDate();
        if (isWeekend(d)) {
            return "MARKET CLOSED (" + d.getDayOfWeek().name() + ")";
        }
        String holiday = getHolidayName(d);
        if (holiday != null) {
            return "HOLIDAY CLOSED (" + holiday + ")";
        }
        boolean nse = isNseOpenAt(now);
        boolean mcx = isMcxOpenAt(now);
        if (nse && mcx) return "NSE & MCX LIVE";
        if (mcx) return "NSE CLOSED • MCX LIVE";
        LocalTime t = now.toLocalTime();
        if (t.isBefore(MCX_OPEN)) return "PRE-OPEN • CLOSED";
        return "AFTER HOURS • CLOSED";
    }

    public static Map<String, Object> buildStatusPayload() {
        ZonedDateTime now = nowIst();
        LocalDate d = now.toLocalDate();
        boolean nse = isNseOpenAt(now);
        boolean mcx = isMcxOpenAt(now);
        String holiday = getHolidayName(d);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("nseOpen", nse);
        m.put("mcxOpen", mcx);
        m.put("marketOpen", nse || mcx);
        m.put("isWeekend", isWeekend(d));
        m.put("isHoliday", holiday != null);
        if (holiday != null) m.put("holidayName", holiday);
        m.put("marketStatus", getStatusLabel(now));
        return m;
    }
}

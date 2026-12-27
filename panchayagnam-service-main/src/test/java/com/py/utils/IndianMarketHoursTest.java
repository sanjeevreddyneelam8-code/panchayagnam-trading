package com.py.utils;

import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.time.ZonedDateTime;

import static org.junit.jupiter.api.Assertions.*;

class IndianMarketHoursTest {

    @Test
    void sundayShouldBeClosedForNseAndMcx() {
        ZonedDateTime sundayNight = ZonedDateTime.of(2026, 12, 27, 22, 30, 0, 0, IndianMarketHours.IST);
        assertTrue(IndianMarketHours.isWeekend(sundayNight.toLocalDate()));
        assertFalse(IndianMarketHours.isTradingDay(sundayNight.toLocalDate()));
        assertFalse(IndianMarketHours.isNseOpenAt(sundayNight));
        assertFalse(IndianMarketHours.isMcxOpenAt(sundayNight));
    }

    @Test
    void officialExchangeHolidayShouldBeClosed() {
        LocalDate christmas = LocalDate.of(2026, 12, 25);
        assertEquals("Christmas", IndianMarketHours.getHolidayName(christmas));
        assertFalse(IndianMarketHours.isTradingDay(christmas));
        assertFalse(IndianMarketHours.isNseOpenAt(ZonedDateTime.of(2026, 12, 25, 11, 0, 0, 0, IndianMarketHours.IST)));
        assertFalse(IndianMarketHours.isMcxOpenAt(ZonedDateTime.of(2026, 12, 25, 18, 0, 0, 0, IndianMarketHours.IST)));
    }

    @Test
    void weekdaySessionBoundariesMatchNseAndMcx() {
        // Monday Dec 28, 2026
        assertFalse(IndianMarketHours.isNseOpenAt(ZonedDateTime.of(2026, 12, 28, 9, 14, 0, 0, IndianMarketHours.IST)));
        assertTrue(IndianMarketHours.isNseOpenAt(ZonedDateTime.of(2026, 12, 28, 9, 15, 0, 0, IndianMarketHours.IST)));
        assertTrue(IndianMarketHours.isNseOpenAt(ZonedDateTime.of(2026, 12, 28, 15, 30, 0, 0, IndianMarketHours.IST)));
        assertFalse(IndianMarketHours.isNseOpenAt(ZonedDateTime.of(2026, 12, 28, 15, 31, 0, 0, IndianMarketHours.IST)));

        assertTrue(IndianMarketHours.isMcxOpenAt(ZonedDateTime.of(2026, 12, 28, 9, 0, 0, 0, IndianMarketHours.IST)));
        assertTrue(IndianMarketHours.isMcxOpenAt(ZonedDateTime.of(2026, 12, 28, 21, 0, 0, 0, IndianMarketHours.IST)));
        assertFalse(IndianMarketHours.isMcxOpenAt(ZonedDateTime.of(2026, 12, 28, 23, 35, 0, 0, IndianMarketHours.IST)));
    }
}

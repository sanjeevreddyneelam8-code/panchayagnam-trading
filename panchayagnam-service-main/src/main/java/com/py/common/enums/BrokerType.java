package com.py.common.enums;

import com.fasterxml.jackson.annotation.JsonCreator;

public enum BrokerType {
    ANGELONE,
    MOTILAL,
    DHAN,
    UPSTOX,
    PROFITMART,
    GOODWILL,
    ZERODHA,
    GROWW,
    FYERS,
    KOTAKNEO,
    FIVEPAISA,
    ALICEBLUE,
    SHOONYA,
    FLATTRADE,
    ICICIDIRECT,
    HDFCSKY,
    AXISDIRECT,
    SBISEC,
    SHAREKHAN,
    IIFL,
    PAYTMMONEY,
    NUVAMA,
    ANANDRATHI,
    CHOICE,
    SAMCO,
    ESPRESSO,
    FIRSTOCK,
    TRADEJINI,
    JAINAM,
    MASTERTRUST,
    SMCGLOBAL,
    BAJAJ,
    RMONEY,
    ADITYABIRLA,
    STOXKART;

    @JsonCreator
    public static BrokerType fromString(String value) {
        if (value == null) return null;
        String upper = value.trim().toUpperCase().replaceAll("[^A-Z0-9]", "");
        if (upper.contains("GOODW")) return GOODWILL;
        if (upper.contains("ANGEL")) return ANGELONE;
        if (upper.contains("MOTILAL")) return MOTILAL;
        if (upper.contains("DHAN")) return DHAN;
        if (upper.contains("UPSTOX")) return UPSTOX;
        if (upper.contains("PROFIT")) return PROFITMART;
        if (upper.contains("ZERODHA") || upper.contains("KITE")) return ZERODHA;
        if (upper.contains("GROWW")) return GROWW;
        if (upper.contains("FYERS")) return FYERS;
        if (upper.contains("KOTAK")) return KOTAKNEO;
        if (upper.contains("5PAISA") || upper.contains("FIVEPAISA") || upper.contains("PAISA5")) return FIVEPAISA;
        if (upper.contains("ALICE")) return ALICEBLUE;
        if (upper.contains("SHOONYA") || upper.contains("FINVASIA")) return SHOONYA;
        if (upper.contains("FLATTRADE")) return FLATTRADE;
        if (upper.contains("ICICI") || upper.contains("BREEZE")) return ICICIDIRECT;
        if (upper.contains("HDFC")) return HDFCSKY;
        if (upper.contains("AXIS")) return AXISDIRECT;
        if (upper.contains("SBI")) return SBISEC;
        if (upper.contains("SHAREKHAN")) return SHAREKHAN;
        if (upper.contains("IIFL")) return IIFL;
        if (upper.contains("PAYTM")) return PAYTMMONEY;
        if (upper.contains("NUVAMA") || upper.contains("EDELWEISS")) return NUVAMA;
        if (upper.contains("ANAND")) return ANANDRATHI;
        if (upper.contains("CHOICE") || upper.contains("JIFY")) return CHOICE;
        if (upper.contains("SAMCO")) return SAMCO;
        if (upper.contains("ESPRESSO")) return ESPRESSO;
        if (upper.contains("FIRSTOCK")) return FIRSTOCK;
        if (upper.contains("TRADEJINI")) return TRADEJINI;
        if (upper.contains("JAINAM")) return JAINAM;
        if (upper.contains("MASTER")) return MASTERTRUST;
        if (upper.contains("SMC")) return SMCGLOBAL;
        if (upper.contains("BAJAJ")) return BAJAJ;
        if (upper.contains("RMONEY")) return RMONEY;
        if (upper.contains("ADITYA") || upper.contains("BIRLA")) return ADITYABIRLA;
        if (upper.contains("STOXKART")) return STOXKART;
        for (BrokerType b : values()) {
            if (b.name().equalsIgnoreCase(upper)) return b;
        }
        throw new IllegalArgumentException("Unknown BrokerType: " + value);
    }

    public boolean isNorenBroker() {
        return this == PROFITMART || this == SHOONYA || this == FLATTRADE;
    }

    public boolean isOAuthBroker() {
        return this == ZERODHA || this == UPSTOX || this == FYERS || this == ALICEBLUE
                || this == FLATTRADE || this == FIVEPAISA || this == ICICIDIRECT
                || this == HDFCSKY || this == AXISDIRECT || this == SBISEC
                || this == SHAREKHAN || this == IIFL || this == PAYTMMONEY
                || this == NUVAMA || this == ANANDRATHI || this == CHOICE
                || this == SAMCO || this == ESPRESSO || this == TRADEJINI
                || this == JAINAM || this == MASTERTRUST || this == SMCGLOBAL
                || this == BAJAJ || this == RMONEY || this == ADITYABIRLA
                || this == STOXKART;
    }
}


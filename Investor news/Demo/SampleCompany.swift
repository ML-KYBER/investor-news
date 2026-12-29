import Foundation

enum SampleCompany {
    static let slug = Demo.samplePrefix + "tindvik"
    static let name = "Tindvik Energi"
    static let price = 142.0
    static let shares = 24.0

    static var company: Company {
        Company(name: name, slug: slug, squareLogoUrl: Demo.picture("tindvik-logo"))
    }

    private struct Period {
        let year: Int
        var quarter: Int?
        let revenue: Double
        let ebitda: Double
        let ebit: Double
        let net: Double
        let equity: Double
        let assets: Double
        let netDebt: Double
        var dividend: Double?
        let price: Double
    }

    private static let years = [
        Period(year: 2020, revenue: 905, ebitda: 112, ebit: 52, net: 36, equity: 640, assets: 1290, netDebt: 260, dividend: 0.5, price: 48),
        Period(year: 2021, revenue: 1040, ebitda: 133, ebit: 68, net: 48, equity: 676, assets: 1350, netDebt: 250, dividend: 0.5, price: 71),
        Period(year: 2022, revenue: 1126, ebitda: 130, ebit: 60, net: 40, equity: 704, assets: 1430, netDebt: 285, dividend: 0.5, price: 62),
        Period(year: 2023, revenue: 1287, ebitda: 163, ebit: 84, net: 58, equity: 750, assets: 1510, netDebt: 270, dividend: 0.75, price: 84),
        Period(year: 2024, revenue: 1498, ebitda: 202, ebit: 117, net: 82, equity: 814, assets: 1610, netDebt: 240, dividend: 1, price: 103),
        Period(year: 2025, revenue: 1764, ebitda: 249, ebit: 154, net: 109, equity: 899, assets: 1720, netDebt: 210, dividend: 1.5, price: 121),
    ]

    private static let quarters = [
        Period(year: 2024, quarter: 4, revenue: 412, ebitda: 57, ebit: 36, net: 25, equity: 814, assets: 1610, netDebt: 240, price: 103),
        Period(year: 2025, quarter: 1, revenue: 398, ebitda: 54, ebit: 31, net: 21, equity: 811, assets: 1625, netDebt: 262, price: 98),
        Period(year: 2025, quarter: 2, revenue: 431, ebitda: 60, ebit: 37, net: 26, equity: 837, assets: 1660, netDebt: 248, price: 106),
        Period(year: 2025, quarter: 3, revenue: 446, ebitda: 63, ebit: 39, net: 28, equity: 865, assets: 1690, netDebt: 231, price: 112),
        Period(year: 2025, quarter: 4, revenue: 489, ebitda: 72, ebit: 47, net: 34, equity: 899, assets: 1720, netDebt: 210, price: 121),
        Period(year: 2026, quarter: 1, revenue: 468, ebitda: 70, ebit: 45, net: 32, equity: 895, assets: 1735, netDebt: 236, price: 117),
        Period(year: 2026, quarter: 2, revenue: 507, ebitda: 80, ebit: 55, net: 40, equity: 935, assets: 1780, netDebt: 214, price: 126),
        Period(year: 2026, quarter: 3, revenue: 528, ebitda: 86, ebit: 60, net: 44, equity: 979, assets: 1825, netDebt: 190, price: 138),
    ]

    static func statements(_ slug: String) -> Statements? {
        guard Demo.isOn, slug == Self.slug else { return nil }
        return Statements.build((years + quarters).map { figures($0) })
    }

    static func profile(_ slug: String) -> CompanyProfile? {
        guard Demo.isOn, slug == Self.slug else { return nil }
        let trailing = quarters.suffix(4)
        let json: [String: Any] = [
            "name": name,
            "description": "Builds drive and control systems for offshore wind turbines and services them under long contracts.",
            "sector": ["sectorname": "Industrials", "industry": "Electrical Equipment"],
            "marketData": ["marketCap": price * shares * 1_000_000, "numberOfShares": Int(shares * 1_000_000)],
            "defaultInstrument": [
                "symbol": "TINDV",
                "priceData": ["lastPrice": price, "tradeCurrency": "DKK"],
                "fundamentalData": ["eps": trailing.map(\.net).reduce(0, +) / shares, "dividend": years.last?.dividend ?? 0],
            ],
        ]
        return (try? JSONSerialization.data(withJSONObject: json)).flatMap { try? JSONDecoder().decode(CompanyProfile.self, from: $0) }
    }

    private static func figures(_ period: Period) -> FinancialYear {
        let million = 1_000_000.0
        let cap = period.price * shares
        let value = cap + period.netDebt
        let isYear = period.quarter == nil
        let eps = period.net / shares
        return FinancialYear(
            year: period.year,
            quarter: period.quarter,
            currency: "DKK",
            revenue: period.revenue * million,
            ebitda: period.ebitda * million,
            ebitReported: period.ebit * million,
            ebitPercent: period.ebit / period.revenue,
            ptp: period.net / 0.78 * million,
            netIncome: period.net * million,
            epsReported: eps,
            dividend: period.dividend,
            dividendYield: period.dividend.map { $0 / period.price },
            pe: isYear ? period.price / eps : nil,
            evEbit: isYear ? value / period.ebit : nil,
            evEbitda: isYear ? value / period.ebitda : nil,
            evSales: isYear ? value / period.revenue : nil,
            pb: cap / period.equity,
            roe: isYear ? period.net / period.equity : nil,
            roi: isYear ? period.ebit / (period.equity + period.netDebt) : nil,
            equityRatio: period.equity / period.assets,
            gearingRatio: period.netDebt / period.equity,
            marketCap: cap * million,
            enterpriseValue: value * million,
            sharesTotal: shares * million,
            sharePrice: period.price
        )
    }
}

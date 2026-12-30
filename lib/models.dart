class Coin {
  final String symbol;
  final String id;
  final String name;
  final String shortName;

  const Coin(this.symbol, this.id, this.name, this.shortName);
}

/// Established liquid coins only. Tiny coins are never eligible.
const coins = <Coin>[
  Coin('BTCUSDT', 'bitcoin', 'Bitcoin', 'BTC'),
  Coin('ETHUSDT', 'ethereum', 'Ethereum', 'ETH'),
  Coin('BNBUSDT', 'binancecoin', 'BNB', 'BNB'),
  Coin('XRPUSDT', 'ripple', 'XRP', 'XRP'),
  Coin('SOLUSDT', 'solana', 'Solana', 'SOL'),
  Coin('TRXUSDT', 'tron', 'TRON', 'TRX'),
  Coin('DOGEUSDT', 'dogecoin', 'Dogecoin', 'DOGE'),
  Coin('ADAUSDT', 'cardano', 'Cardano', 'ADA'),
  Coin('AVAXUSDT', 'avalanche-2', 'Avalanche', 'AVAX'),
  Coin('LINKUSDT', 'chainlink', 'Chainlink', 'LINK'),
  Coin('TONUSDT', 'the-open-network', 'Toncoin', 'TON'),
  Coin('DOTUSDT', 'polkadot', 'Polkadot', 'DOT'),
  Coin('BCHUSDT', 'bitcoin-cash', 'Bitcoin Cash', 'BCH'),
  Coin('NEARUSDT', 'near', 'NEAR', 'NEAR'),
  Coin('LTCUSDT', 'litecoin', 'Litecoin', 'LTC'),
  Coin('UNIUSDT', 'uniswap', 'Uniswap', 'UNI'),
  Coin('ICPUSDT', 'internet-computer', 'Internet Computer', 'ICP'),
  Coin('APTUSDT', 'aptos', 'Aptos', 'APT'),
  Coin('SUIUSDT', 'sui', 'Sui', 'SUI'),
  Coin('XLMUSDT', 'stellar', 'Stellar', 'XLM'),
  Coin('HBARUSDT', 'hedera-hashgraph', 'Hedera', 'HBAR'),
  Coin('SHIBUSDT', 'shiba-inu', 'Shiba Inu', 'SHIB'),
];

Coin coinBySymbol(String symbol) =>
    coins.firstWhere((coin) => coin.symbol == symbol, orElse: () => coins.first);

bool isAllowedCoin(String symbol) => coins.any((coin) => coin.symbol == symbol);

class Candle {
  final DateTime time;
  final double close;
  final double high;
  final double low;
  final double volume;
  const Candle(this.time, this.close, {double? high, double? low, this.volume = 0})
      : high = high ?? close,
        low = low ?? close;
}

class DipSignal {
  final String symbol;
  final bool falling;
  final bool wellBelowRange;
  final bool sellingSlowing;
  final bool turningUp;
  final double recentAverage;
  final double recentLow;
  final String reason;

  const DipSignal({
    required this.symbol,
    required this.falling,
    required this.wellBelowRange,
    required this.sellingSlowing,
    required this.turningUp,
    required this.recentAverage,
    required this.recentLow,
    required this.reason,
  });

  bool get readyToBuy => falling && wellBelowRange && sellingSlowing && turningUp;
}

class Holding {
  final String symbol;
  final double qty;
  final double costUsd;
  final double peakQty;
  final int dcaAdds;
  final bool soldAtAth;
  final double athAtSale;
  final DateTime? lastBuyAt;
  final double lastBuyPrice;

  const Holding({
    required this.symbol,
    required this.qty,
    required this.costUsd,
    double? peakQty,
    this.dcaAdds = 0,
    this.soldAtAth = false,
    this.athAtSale = 0,
    this.lastBuyAt,
    this.lastBuyPrice = 0,
  }) : peakQty = peakQty ?? qty;

  double get avgCost => qty > 0 ? costUsd / qty : 0;

  Holding copyWith({
    double? qty,
    double? costUsd,
    double? peakQty,
    int? dcaAdds,
    bool? soldAtAth,
    double? athAtSale,
    DateTime? lastBuyAt,
    double? lastBuyPrice,
  }) {
    return Holding(
      symbol: symbol,
      qty: qty ?? this.qty,
      costUsd: costUsd ?? this.costUsd,
      peakQty: peakQty ?? this.peakQty,
      dcaAdds: dcaAdds ?? this.dcaAdds,
      soldAtAth: soldAtAth ?? this.soldAtAth,
      athAtSale: athAtSale ?? this.athAtSale,
      lastBuyAt: lastBuyAt ?? this.lastBuyAt,
      lastBuyPrice: lastBuyPrice ?? this.lastBuyPrice,
    );
  }

  Map<String, dynamic> toJson() => {
        'symbol': symbol,
        'qty': qty,
        'costUsd': costUsd,
        'peakQty': peakQty,
        'dcaAdds': dcaAdds,
        'soldAtAth': soldAtAth,
        'athAtSale': athAtSale,
        'lastBuyAt': lastBuyAt?.toIso8601String(),
        'lastBuyPrice': lastBuyPrice,
      };

  factory Holding.fromJson(Map<String, dynamic> json) => Holding(
        symbol: json['symbol'] as String,
        qty: (json['qty'] as num).toDouble(),
        costUsd: (json['costUsd'] as num).toDouble(),
        peakQty: (json['peakQty'] as num?)?.toDouble(),
        dcaAdds: (json['dcaAdds'] as num?)?.toInt() ?? 0,
        soldAtAth: json['soldAtAth'] == true,
        athAtSale: (json['athAtSale'] as num?)?.toDouble() ?? 0,
        lastBuyAt: DateTime.tryParse(json['lastBuyAt']?.toString() ?? ''),
        lastBuyPrice: (json['lastBuyPrice'] as num?)?.toDouble() ?? 0,
      );
}

class ValuePoint {
  final DateTime at;
  final double valueUsd;
  const ValuePoint(this.at, this.valueUsd);

  Map<String, dynamic> toJson() => {'at': at.toIso8601String(), 'valueUsd': valueUsd};

  factory ValuePoint.fromJson(Map<String, dynamic> json) => ValuePoint(
        DateTime.parse(json['at'] as String),
        (json['valueUsd'] as num).toDouble(),
      );
}

class ActionLog {
  final DateTime at;
  final String kind;
  final String symbol;
  final String reason;
  final double? usd;

  const ActionLog({
    required this.at,
    required this.kind,
    required this.symbol,
    required this.reason,
    this.usd,
  });

  Map<String, dynamic> toJson() => {
        'at': at.toIso8601String(),
        'kind': kind,
        'symbol': symbol,
        'reason': reason,
        'usd': usd,
      };

  factory ActionLog.fromJson(Map<String, dynamic> json) => ActionLog(
        at: DateTime.parse(json['at'] as String),
        kind: json['kind'] as String? ?? 'note',
        symbol: json['symbol'] as String? ?? '',
        reason: json['reason'] as String? ?? '',
        usd: (json['usd'] as num?)?.toDouble(),
      );
}

class AiPick {
  final Coin coin;
  final double score;
  final String reason;
  final int upsideLow;
  final int upsideHigh;
  final String confidence;
  final List<String> sources;

  const AiPick({
    required this.coin,
    required this.score,
    required this.reason,
    required this.upsideLow,
    required this.upsideHigh,
    required this.confidence,
    required this.sources,
  });
}

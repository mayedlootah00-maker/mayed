import 'config.dart';
import 'format.dart';
import 'models.dart';

class StrategyAction {
  final String kind;
  final String symbol;
  final double usd;
  final double qty;
  final String reason;

  const StrategyAction({
    required this.kind,
    required this.symbol,
    required this.reason,
    this.usd = 0,
    this.qty = 0,
  });
}

class StrategyPlan {
  final List<StrategyAction> actions;
  final String status;
  final List<String> notes;

  const StrategyPlan({
    required this.actions,
    required this.status,
    required this.notes,
  });
}

class StrategySnapshot {
  final List<Holding> holdings;
  final Map<String, double> prices;
  final Map<String, double> athPrices;
  final List<AiPick> picks;
  final List<Coin> liquid;
  final Map<String, DipSignal> dips;
  final double capUsd;
  final double perCoinLimitUsd;
  final double usdtFree;
  final bool sellAllAtAth;
  final double partialSellPct;
  final double athNearPct;
  final double cashReservePct;
  final DateTime now;

  StrategySnapshot({
    required this.holdings,
    required this.prices,
    required this.athPrices,
    required this.picks,
    required this.liquid,
    required this.dips,
    required this.capUsd,
    required this.perCoinLimitUsd,
    required this.usdtFree,
    this.sellAllAtAth = true,
    this.partialSellPct = 80,
    this.athNearPct = 2,
    this.cashReservePct = 25,
    DateTime? now,
  }) : now = now ?? DateTime.fromMillisecondsSinceEpoch(0);

  double get investedCost => holdings.fold(0, (sum, holding) => sum + holding.costUsd);

  double get holdingsValue => holdings.fold(0, (sum, holding) {
        return sum + holding.qty * (prices[holding.symbol] ?? 0);
      });
}

const minOrderUsd = 10.0;
const maxPositions = 4;
const maxBuySteps = 3;

List<Coin> liquidCoins(Map<String, Map<String, double>> fundamentals) {
  final ranked = [...coins];
  ranked.sort((a, b) {
    final aCap = fundamentals[a.id]?['marketCap'] ?? 0;
    final bCap = fundamentals[b.id]?['marketCap'] ?? 0;
    if (aCap != bCap) return bCap.compareTo(aCap);
    final aVol = fundamentals[a.id]?['volume'] ?? 0;
    final bVol = fundamentals[b.id]?['volume'] ?? 0;
    return bVol.compareTo(aVol);
  });
  final liquid = ranked.where((coin) {
    final stats = fundamentals[coin.id];
    if (stats == null) return true;
    final cap = stats['marketCap'] ?? 0;
    final volume = stats['volume'] ?? 0;
    if (cap > 0 && cap < 2000000000) return false;
    if (volume > 0 && volume < 20000000) return false;
    return true;
  }).take(20).toList();
  return liquid.isEmpty ? coins.take(20).toList() : liquid;
}

bool lossFloorHit(StrategySnapshot snap, double maxLossPct) {
  if (snap.investedCost <= 0) return false;
  final floor = snap.investedCost * (1 - maxLossPct / 100);
  return snap.holdingsValue <= floor;
}

double athDistancePct(double price, double ath) {
  if (ath <= 0 || price <= 0) return 0;
  return ((ath - price) / ath) * 100;
}

bool nearAllTimeHigh(double price, double ath, double nearPct) {
  if (ath <= 0 || price <= 0) return false;
  return price >= ath * (1 - nearPct / 100);
}

DipSignal readDip(String symbol, List<Candle> candles, double price) {
  final name = coinBySymbol(symbol).shortName;
  if (candles.length < 8 || price <= 0) {
    return DipSignal(
      symbol: symbol,
      falling: false,
      wellBelowRange: false,
      sellingSlowing: false,
      turningUp: false,
      recentAverage: price,
      recentLow: price,
      reason: 'Waiting for a dip on $name. Not enough recent prices yet, so the money stays in USDT.',
    );
  }
  final window = candles.length > 30 ? candles.sublist(candles.length - 30) : candles;
  final average = window.map((c) => c.close).reduce((a, b) => a + b) / window.length;
  final low = window.map((c) => c.low).reduce((a, b) => a < b ? a : b);
  final high = window.map((c) => c.high).reduce((a, b) => a > b ? a : b);
  final falling = price <= average * 0.97 && price <= high * 0.92;
  final wellBelow = price <= average * 0.94 || price <= low * 1.03;
  final recent = window.sublist(window.length - 3);
  final earlier = window.sublist(window.length - 9, window.length - 3);
  final recentVol = recent.map((c) => c.volume).reduce((a, b) => a + b) / recent.length;
  final earlierVol = earlier.map((c) => c.volume).reduce((a, b) => a + b) / earlier.length;
  final recentRange = recent.map((c) => (c.high - c.low).abs()).reduce((a, b) => a + b) / recent.length;
  final earlierRange = earlier.map((c) => (c.high - c.low).abs()).reduce((a, b) => a + b) / earlier.length;
  final sellingSlowing = (earlierVol > 0 && recentVol <= earlierVol * 0.92) || recentRange <= earlierRange * 0.9;
  final last = window.last;
  final prev = window[window.length - 2];
  final turningUp = last.close > prev.close && last.close >= low * 1.008 && price <= low * 1.05;
  final ready = falling && wellBelow && sellingSlowing && turningUp;
  final reason = ready
      ? '$name fell below its recent range, selling slowed, and the price turned up from the low. Beta Two can buy a small step and keep cash for a deeper dip.'
      : !falling
          ? 'Waiting for a dip on $name. The price is not well below its recent range yet, so the money stays in USDT.'
          : !wellBelow
              ? '$name is easing, but it is not far enough below its recent average. Waiting.'
              : !sellingSlowing
                  ? '$name is falling, but selling has not slowed yet. Waiting before buying.'
                  : '$name is near a low, but the price has not turned up yet. Waiting for a bottoming sign.';
  return DipSignal(
    symbol: symbol,
    falling: falling,
    wellBelowRange: wellBelow,
    sellingSlowing: sellingSlowing,
    turningUp: turningUp,
    recentAverage: average,
    recentLow: low,
    reason: reason,
  );
}

StrategyPlan planStrategy(StrategySnapshot snap) {
  final actions = <StrategyAction>[];
  final notes = <String>[];
  final liquidSymbols = snap.liquid.map((coin) => coin.symbol).toSet();
  var invested = snap.investedCost;
  var cash = snap.usdtFree;
  final reserve = snap.capUsd * (snap.cashReservePct / 100);
  final working = {for (final holding in snap.holdings) holding.symbol: holding};

  for (final holding in snap.holdings) {
    if (holding.qty <= 0) continue;
    final price = snap.prices[holding.symbol] ?? 0;
    final ath = snap.athPrices[holding.symbol] ?? 0;
    if (price <= 0) continue;
    if (ath <= 0) {
      notes.add('ATH unavailable');
      continue;
    }
    if (holding.soldAtAth && ath <= holding.athAtSale * 1.001) continue;
    if (!nearAllTimeHigh(price, ath, snap.athNearPct)) continue;
    final fraction = snap.sellAllAtAth ? 1.0 : (snap.partialSellPct.clamp(1, 99) / 100);
    final qty = holding.qty * fraction;
    final usd = qty * price;
    if (qty <= 0) continue;
    final name = coinBySymbol(holding.symbol).name;
    final gap = athDistancePct(price, ath);
    final why = snap.sellAllAtAth
        ? '$name reached its all-time high of ${formatUsd(ath)} (${gap.toStringAsFixed(1)}% from that peak), so Beta Two sold the position.'
        : '$name reached its all-time high of ${formatUsd(ath)} (${gap.toStringAsFixed(1)}% from that peak), so Beta Two sold ${snap.partialSellPct.toStringAsFixed(0)}% and kept the rest.';
    actions.add(StrategyAction(kind: 'sell', symbol: holding.symbol, qty: qty, usd: usd, reason: why));
    final remainQty = holding.qty - qty;
    final remainCost = holding.qty > 0 ? holding.costUsd * (remainQty / holding.qty) : 0.0;
    working[holding.symbol] = holding.copyWith(
      qty: remainQty,
      costUsd: remainCost,
      soldAtAth: true,
      athAtSale: ath,
    );
    invested -= holding.costUsd - remainCost;
    cash += usd;
  }

  final ranked = snap.picks.where((pick) => liquidSymbols.contains(pick.coin.symbol)).toList();
  for (final pick in ranked) {
    final dip = snap.dips[pick.coin.symbol];
    if (dip != null) notes.add(dip.reason);
    final heldCount = working.values.where((holding) => holding.qty > 0).length;
    final existing = working[pick.coin.symbol];
    final alreadyHeld = existing != null && existing.qty > 0;
    if (!alreadyHeld && heldCount >= maxPositions) continue;
    if (dip == null || !dip.readyToBuy) continue;
    final steps = existing?.dcaAdds ?? 0;
    if (alreadyHeld && steps >= maxBuySteps) continue;
    if (!alreadyHeld && steps >= maxBuySteps) continue;
    final price = snap.prices[pick.coin.symbol] ?? 0;
    if (price <= 0) continue;
    if (snap.capUsd < minCapUsd) continue;
    if (alreadyHeld) {
      final lastAt = existing.lastBuyAt;
      final lastPrice = existing.lastBuyPrice;
      if (lastAt == null || lastPrice <= 0) continue;
      if (snap.now.difference(lastAt) < const Duration(hours: 24)) continue;
      if (price > lastPrice * 0.97) continue;
    }
    final spentOnCoin = existing?.costUsd ?? 0;
    final roomCap = snap.capUsd - invested;
    final roomCoin = snap.perCoinLimitUsd - spentOnCoin;
    final spendable = cash - reserve;
    final stepCap = snap.perCoinLimitUsd / 2;
    final rawStep = snap.capUsd * 0.10;
    final step = stepCap < minOrderUsd ? 0.0 : rawStep.clamp(minOrderUsd, stepCap).toDouble();
    if (step < minOrderUsd) continue;
    final usd = [step, roomCap, roomCoin, spendable].reduce((a, b) => a < b ? a : b);
    if (usd < minOrderUsd) continue;
    actions.add(StrategyAction(
      kind: 'buy',
      symbol: pick.coin.symbol,
      usd: usd,
      reason: dip.reason,
    ));
    invested += usd;
    cash -= usd;
    final addQty = usd / price;
    if (existing == null || existing.qty <= 0) {
      working[pick.coin.symbol] = Holding(
        symbol: pick.coin.symbol,
        qty: addQty,
        costUsd: usd,
        dcaAdds: 1,
        lastBuyAt: snap.now,
        lastBuyPrice: price,
      );
    } else {
      working[pick.coin.symbol] = existing.copyWith(
        qty: existing.qty + addQty,
        costUsd: existing.costUsd + usd,
        dcaAdds: existing.dcaAdds + 1,
        peakQty: existing.peakQty > existing.qty + addQty ? existing.peakQty : existing.qty + addQty,
        lastBuyAt: snap.now,
        lastBuyPrice: price,
      );
    }
  }

  final buys = actions.where((action) => action.kind == 'buy').toList();
  final sells = actions.where((action) => action.kind == 'sell').toList();
  String status;
  if (sells.isNotEmpty) {
    status = sells.first.reason;
  } else if (buys.isNotEmpty) {
    status = 'Buying a step on ${coinBySymbol(buys.first.symbol).shortName}. Cash stays reserved for deeper dips.';
  } else if (ranked.isNotEmpty) {
    final watch = coinBySymbol(ranked.first.coin.symbol).shortName;
    status = 'Waiting for a dip on $watch';
  } else {
    status = 'Watching the market. Money stays in USDT.';
  }
  if (notes.isEmpty && ranked.isNotEmpty) {
    notes.add('Waiting for a dip on ${ranked.first.coin.shortName}. Beta Two does not buy the moment Allow is pressed.');
  }
  return StrategyPlan(actions: actions, status: status, notes: notes.take(6).toList());
}

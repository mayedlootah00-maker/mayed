import 'package:beta_two/app_store.dart';
import 'package:beta_two/controller.dart';
import 'package:beta_two/main.dart';
import 'package:beta_two/market_data.dart';
import 'package:beta_two/news.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('risk screen is real-money only', (tester) async {
    final controller = AppController(store: MemoryStore());
    await tester.pumpWidget(BetaTwoApp(controller: controller));
    await tester.pump();
    expect(find.textContaining('automated real-money'), findsOneWidget);
    expect(find.textContaining('Check-ins with Mayed\'s desk are ON by default'), findsOneWidget);
    expect(find.textContaining('practice'), findsNothing);
  });

  test('hub html is treated as optional and private', () async {
    final client = MockClient((request) async {
      return http.Response('<html>sign-in</html>', 200, headers: {'content-type': 'text/html'});
    });
    final market = MarketData(httpClient: client);
    final status = await market.hub.probe();
    expect(status.publiclyReachable, isFalse);
    expect(status.note, contains('optional'));
  });

  test('news client can be constructed', () {
    expect(NewsFeed(), isNotNull);
  });
}

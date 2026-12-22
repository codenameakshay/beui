import 'package:beui/beui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _defaults = {'copy': 'Copy', 'count': '{n} of {total} by {who}'};

void main() {
  test('fills placeholders and keeps unknown ones', () {
    const t = BeuiTranslator(_defaults);
    expect(t('copy'), 'Copy');
    expect(t('count', {'n': 1200, 'who': 'Ada'}), '1200 of {total} by Ada');
  });

  testWidgets('labels beat the provider, which beats the defaults', (
    tester,
  ) async {
    late BeuiTranslator plain, labelled;
    Widget app(String copy) => BeuiLocaleProvider(
      messages: {
        'CopyButton': {'copy': copy},
      },
      formatNumber: (n) => '<$n>',
      child: Builder(
        builder: (context) {
          plain = BeuiTranslator.of(context, 'CopyButton', _defaults);
          labelled = BeuiTranslator.of(context, 'CopyButton', _defaults, {
            'copy': 'Mine',
          });
          return const SizedBox();
        },
      ),
    );
    await tester.pumpWidget(app('Kopieren'));
    expect(plain('copy'), 'Kopieren');
    expect(labelled('copy'), 'Mine');
    expect(plain('count', {'n': 3, 'total': 9, 'who': 'x'}), '<3> of <9> by x');
    await tester.pumpWidget(app('Copier'));
    expect(plain('copy'), 'Copier');
  });
}

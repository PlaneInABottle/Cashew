import 'package:budget/colors.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/budgetContainer.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/settingsContainers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Color _testAccent = Color(0xFF008577);

double _linearChannel(int channel) {
  final value = channel / 255.0;
  return value <= 0.04045
      ? value / 12.92
      : ((value + 0.055) / 1.055) *
          ((value + 0.055) / 1.055) *
          ((value + 0.055) / 1.055);
}

double _relativeLuminance(Color color) {
  final opaque = Color.alphaBlend(color, Colors.white);
  final red = (opaque.value >> 16) & 0xFF;
  final green = (opaque.value >> 8) & 0xFF;
  final blue = opaque.value & 0xFF;
  return 0.2126 * _linearChannel(red) +
      0.7152 * _linearChannel(green) +
      0.0722 * _linearChannel(blue);
}

double _contrastRatio(Color foreground, Color background) {
  final foregroundLuminance = _relativeLuminance(foreground);
  final backgroundLuminance = _relativeLuminance(background);
  final lighter = foregroundLuminance > backgroundLuminance
      ? foregroundLuminance
      : backgroundLuminance;
  final darker = foregroundLuminance > backgroundLuminance
      ? backgroundLuminance
      : foregroundLuminance;
  return (lighter + 0.05) / (darker + 0.05);
}

Color _composite(Color foreground, Color background) {
  return Color.alphaBlend(foreground, background);
}

void _applySettings({
  required bool materialYou,
  bool increaseTextContrast = false,
  bool batterySaver = false,
}) {
  appStateSettings['materialYou'] = materialYou;
  appStateSettings['increaseTextContrast'] = increaseTextContrast;
  appStateSettings['batterySaver'] = batterySaver;
  appStateSettings['accentSystemColor'] = false;
  appStateSettings['accentColor'] = toHexString(_testAccent);
  appStateSettings['forceFullDarkBackground'] = false;
  appStateSettings['appAnimations'] = AppAnimations.all.index;
  appStateSettings['outlinedIcons'] = false;
  appStateSettings['expandedNavigationSidebar'] = false;
}

ThemeData _buildTheme(Brightness brightness) {
  final base = ThemeData(
    brightness: brightness,
    fontFamily: appStateSettings['font'],
    fontFamilyFallback: const ['Inter'],
    colorScheme: getColorScheme(brightness),
    useMaterial3: true,
    applyElevationOverlayColor: false,
    typography: Typography.material2014(),
  );
  return generateThemeDataWithExtension(
    themeData: base,
    brightness: brightness,
    accentColor: _testAccent,
  );
}

Map<String, Color> _textLightSurfaces(
    ThemeData themeData, AppColors appColors) {
  return {
    'background': themeData.colorScheme.background,
    'surface': themeData.colorScheme.surface,
    'lightDarkAccent': appColors.colors['lightDarkAccent']!,
    'standardContainerColor': appColors.colors['standardContainerColor']!,
    'canvasContainer': appColors.colors['canvasContainer']!,
    'lightDarkAccentHeavyLight': appColors.colors['lightDarkAccentHeavyLight']!,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> defaultSettings;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    defaultSettings = await getDefaultPreferences();
  });

  setUp(() {
    appStateSettings = Map<String, dynamic>.from(defaultSettings);
    _applySettings(materialYou: true);
  });

  test('textLight meets 4.5:1 on content surfaces in all theme combinations',
      () {
    for (final materialYou in [false, true]) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        _applySettings(
          materialYou: materialYou,
          increaseTextContrast: false,
        );
        final themeData = _buildTheme(brightness);
        final appColors = getAppColors(
          brightness: brightness,
          themeData: themeData,
          accentColor: _testAccent,
        );
        final surfaces = _textLightSurfaces(themeData, appColors);
        final defaultText = appColors.colors['textLight']!;
        final defaultRatios = <String, double>{};
        surfaces.forEach((name, surface) {
          final ratio =
              _contrastRatio(_composite(defaultText, surface), surface);
          defaultRatios[name] = ratio;
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason:
                'default textLight on $name failed for MY=$materialYou $brightness',
          );
        });

        _applySettings(
          materialYou: materialYou,
          increaseTextContrast: true,
        );
        final increasedTheme = _buildTheme(brightness);
        final increasedColors = getAppColors(
          brightness: brightness,
          themeData: increasedTheme,
          accentColor: _testAccent,
        );
        final increasedText = increasedColors.colors['textLight']!;
        _textLightSurfaces(increasedTheme, increasedColors)
            .forEach((name, surface) {
          final ratio =
              _contrastRatio(_composite(increasedText, surface), surface);
          expect(
            ratio,
            greaterThan(defaultRatios[name]!),
            reason:
                'increaseTextContrast should be stronger on $name for MY=$materialYou $brightness',
          );
        });
      }
    }
  });

  testWidgets('getColor returns onSurface for unknown keys', (tester) async {
    _applySettings(materialYou: true);
    late Color unknown;
    late Color onSurface;
    late Color known;
    await tester.pumpWidget(MaterialApp(
      theme: _buildTheme(Brightness.dark),
      home: Builder(builder: (context) {
        unknown = getColor(context, 'missingColorKey');
        known = getColor(context, 'textLight');
        onSurface = Theme.of(context).colorScheme.onSurface;
        return const SizedBox();
      }),
    ));
    expect(unknown, onSurface);
    expect(unknown, isNot(Colors.red));
    expect(known, isNot(Colors.red));
  });

  testWidgets('budget header background keeps header text readable',
      (tester) async {
    const budgetColors = [
      Color(0xFFFFD723),
      Color(0xFF008577),
      Color(0xFF2196F3),
      Color(0xFFFFFFFF),
    ];
    for (final materialYou in [false, true]) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        _applySettings(materialYou: materialYou);
        final themeData = _buildTheme(brightness);
        await tester.pumpWidget(Theme(
          data: themeData,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Builder(builder: (context) {
              final headerTextColor = getColor(context, 'black');
              for (final color in budgetColors) {
                final base = getBudgetHeaderBackgroundColor(
                  context,
                  color.withOpacity(0.8),
                );
                if (brightness == Brightness.dark) {
                  expect(base.alpha, 255);
                  final ratio = _contrastRatio(Colors.white, base);
                  expect(
                    ratio,
                    greaterThanOrEqualTo(4.5),
                    reason:
                        'white header text on $color in dark MY=$materialYou',
                  );
                  expect(
                    _contrastRatio(_composite(headerTextColor, base), base),
                    greaterThanOrEqualTo(4.5),
                  );
                } else {
                  // Light headers use a translucent white wash over the card
                  // color; test the worst-case dark backdrop for black text.
                  final effective = _composite(base, Colors.black);
                  expect(
                    _contrastRatio(
                        _composite(headerTextColor, effective), effective),
                    greaterThanOrEqualTo(4.5),
                    reason: 'light header text on $color MY=$materialYou',
                  );
                }
              }
              return const SizedBox();
            }),
          ),
        ));
        await tester.pump();
      }
    }
  });

  testWidgets('AnimatedGooBackground uses the contrast-safe base color',
      (tester) async {
    _applySettings(materialYou: true);
    const color = Color(0xFFFFD723);
    await tester.pumpWidget(MaterialApp(
      theme: _buildTheme(Brightness.dark),
      home: Scaffold(
        body: SizedBox(
          width: 320,
          height: 120,
          child: AnimatedGooBackground(
            color: color.withOpacity(0.8),
            randomOffset: 4,
          ),
        ),
      ),
    ));
    await tester.pump();
    final context = tester.element(find.byType(AnimatedGooBackground));
    final base =
        getBudgetHeaderBackgroundColor(context, color.withOpacity(0.8));
    final container = tester.widget<Container>(find
        .descendant(
          of: find.byType(AnimatedGooBackground),
          matching: find.byType(Container),
        )
        .first);
    final decoration = container.decoration as BoxDecoration;
    expect(decoration.color, base);
    expect(_contrastRatio(Colors.white, base), greaterThanOrEqualTo(4.5));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'outlined settings description is readable with long Turkish text',
      (tester) async {
    _applySettings(materialYou: true);
    const description =
        'Tema, dil, hesap yedekleme, dışa aktarma ve gizlilik seçeneklerini '
        'buradan yönetebilirsiniz. Uzun açıklamalar taşmadan okunabilir '
        'kalmalıdır.';
    final themeData = _buildTheme(Brightness.dark);
    await tester.pumpWidget(MaterialApp(
      theme: themeData,
      home: Scaffold(
        body: ColoredBox(
          color: themeData.colorScheme.background,
          child: SizedBox(
            width: 320,
            child: SettingsContainerOutlined(
              title: 'Ayarlar ve Özelleştirme',
              description: description,
              icon: Icons.settings,
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    final descriptionElement = tester.element(find.text(description));
    final style = DefaultTextStyle.of(descriptionElement).style;
    expect(style.fontSize, greaterThanOrEqualTo(12));
    expect(style.color, isNotNull);
    final effectiveText = _composite(
      style.color!,
      themeData.colorScheme.background,
    );
    expect(
      _contrastRatio(effectiveText, themeData.colorScheme.background),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('shared bottom sheet shows drag handle above title',
      (tester) async {
    _applySettings(materialYou: true);
    final themeData = _buildTheme(Brightness.dark);
    await tester.pumpWidget(MaterialApp(
      theme: themeData,
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            key: const Key('open-sheet'),
            onPressed: () {
              openBottomSheet(
                context,
                PopupFramework(
                  title: 'Sheet',
                  showCloseButton: true,
                  child: const SizedBox(height: 120, child: Text('body')),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();

    final handleFinder = find.byKey(const Key('bottom-sheet-drag-handle'));
    expect(handleFinder, findsOneWidget);
    final titleFinder = find.text('Sheet');
    expect(titleFinder, findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    final handleRect = tester.getRect(handleFinder);
    final titleRect = tester.getRect(titleFinder);
    expect(handleRect.bottom, lessThanOrEqualTo(titleRect.top));

    await tester.drag(handleFinder, const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(find.text('Sheet'), findsNothing);
  });

  testWidgets('shared bottom sheet handle works with customBuilder',
      (tester) async {
    _applySettings(materialYou: true);
    final themeData = _buildTheme(Brightness.light);
    await tester.pumpWidget(MaterialApp(
      theme: themeData,
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            key: const Key('open-custom-sheet'),
            onPressed: () {
              openBottomSheet(
                context,
                const SizedBox.shrink(),
                customBuilder: (context, scrollController, sheetState) {
                  return CustomScrollView(
                    controller: scrollController,
                    slivers: [
                      SliverToBoxAdapter(
                        child: PopupFramework(
                          title: 'Custom',
                          bottomSafeAreaExtraPadding: false,
                          child: const SizedBox(height: 120),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.byKey(const Key('open-custom-sheet')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bottom-sheet-drag-handle')), findsOneWidget);
    expect(find.text('Custom'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

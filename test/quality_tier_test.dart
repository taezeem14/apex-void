import 'package:apex_void/core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('resolveQualityTier', () {
    test(
      'auto resolves to medium by default and low when preferLow is true',
      () {
        expect(
          resolveQualityTier(QualityPreference.auto),
          ResolvedQuality.medium,
        );
        expect(
          resolveQualityTier(QualityPreference.auto, preferLow: true),
          ResolvedQuality.low,
        );
      },
    );

    test('explicit preferences ignore preferLow', () {
      expect(resolveQualityTier(QualityPreference.low), ResolvedQuality.low);
      expect(
        resolveQualityTier(QualityPreference.medium, preferLow: true),
        ResolvedQuality.medium,
      );
      expect(
        resolveQualityTier(QualityPreference.high, preferLow: true),
        ResolvedQuality.high,
      );
    });
  });

  group('profileForQuality', () {
    test('low tier disables expensive effects and targets 30 FPS', () {
      final profile = profileForQuality(QualityPreference.low);

      expect(profile.renderScale, 0.70);
      expect(profile.shadowStrength, 0.0);
      expect(profile.ssrEnabled, isFalse);
      expect(profile.godRaysEnabled, isFalse);
      expect(profile.bloomEnabled, isFalse);
      expect(profile.targetFps, 30);
    });

    test('medium tier matches balanced 60 FPS budget', () {
      final profile = profileForQuality(QualityPreference.medium);

      expect(profile.renderScale, 0.85);
      expect(profile.shadowStrength, 1.0);
      expect(profile.shadowMapResolution, 1024);
      expect(profile.shadowCascadeCount, 2);
      expect(profile.targetFps, 60);
    });

    test(
      'high tier enables full post-processing and 2048 4-cascade shadows',
      () {
        final profile = profileForQuality(QualityPreference.high);

        expect(profile.renderScale, 1.0);
        expect(profile.shadowStrength, 1.0);
        expect(profile.shadowMapResolution, 2048);
        expect(profile.shadowCascadeCount, 4);
        expect(profile.ssrEnabled, isTrue);
        expect(profile.godRaysEnabled, isTrue);
        expect(profile.bloomEnabled, isTrue);
        expect(profile.targetFps, 60);
      },
    );

    test('auto profile tracks resolved tier with preferLow fallback', () {
      final defaultAuto = profileForQuality(QualityPreference.auto);
      final medium = profileForQuality(QualityPreference.medium);
      expect(defaultAuto.renderScale, medium.renderScale);
      expect(defaultAuto.targetFps, medium.targetFps);
      expect(defaultAuto.shadowMapResolution, medium.shadowMapResolution);
      expect(defaultAuto.shadowCascadeCount, medium.shadowCascadeCount);

      final fallbackAuto = profileForQuality(
        QualityPreference.auto,
        preferLow: true,
      );
      final low = profileForQuality(QualityPreference.low);
      expect(fallbackAuto.renderScale, low.renderScale);
      expect(fallbackAuto.shadowStrength, low.shadowStrength);
      expect(fallbackAuto.ssrEnabled, low.ssrEnabled);
      expect(fallbackAuto.godRaysEnabled, low.godRaysEnabled);
      expect(fallbackAuto.bloomEnabled, low.bloomEnabled);
      expect(fallbackAuto.targetFps, low.targetFps);
    });
  });
}

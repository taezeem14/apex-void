import 'dart:typed_data';

import 'package:apex_void/audio/audio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AudioMixer and PcmSynth', () {
    test(
      'crossfades engine layers, enforces impact cooldown, and mutes cleanly',
      () {
        final mixer = AudioMixer();
        mixer.update(
          dt: 0.1,
          rpm: 1200.0,
          redlineRpm: 8000.0,
          throttle: 0.1,
          isBoosting: false,
          maxSkidIntensity: 0.0,
          speedMs: 5.0,
          impactImpulse: 0.0,
          isDrifting: false,
          crowdProximity: 0.0,
          raceIntensity: 0.2,
        );
        final idleSub = mixer.engineSubGain;
        final idleHigh = mixer.engineHighGain;

        for (var i = 0; i < 12; i++) {
          mixer.update(
            dt: 0.05,
            rpm: 7800.0,
            redlineRpm: 8000.0,
            throttle: 1.0,
            isBoosting: true,
            maxSkidIntensity: 0.85,
            speedMs: 70.0,
            impactImpulse: i == 0 || i == 1 ? 0.9 : 0.0,
            isDrifting: true,
            crowdProximity: 0.8,
            raceIntensity: 0.9,
          );
          if (i == 0) {
            expect(mixer.impactTriggered, isTrue);
          } else if (i == 1) {
            expect(mixer.impactTriggered, isFalse);
          }
        }

        expect(mixer.engineHighGain, greaterThan(idleHigh));
        expect(mixer.engineSubGain, lessThan(idleSub));
        expect(mixer.turboWhineGain, greaterThan(0.5));
        expect(mixer.windGain, greaterThan(0.5));
        expect(mixer.tyreSquealGain, greaterThan(0.5));

        mixer.settings = const AudioSettings(muted: true);
        mixer.update(
          dt: 0.016,
          rpm: 7800.0,
          redlineRpm: 8000.0,
          throttle: 1.0,
          isBoosting: true,
          maxSkidIntensity: 0.85,
          speedMs: 70.0,
          impactImpulse: 0.0,
          isDrifting: true,
          crowdProximity: 0.8,
          raceIntensity: 0.9,
        );
        expect(mixer.engineSubOutput, 0.0);
        expect(mixer.engineHighOutput, 0.0);
        expect(mixer.tyreSquealOutput, 0.0);
        expect(mixer.musicOutput, 0.0);
        expect(mixer.crowdOutput, 0.0);
      },
    );

    test('PcmSynth produces valid RIFF/WAVE mono PCM16 buffers', () {
      final wav = PcmSynth.generateCountdownBeep();
      expect(wav.length, greaterThan(44));
      final riff = String.fromCharCodes(wav.sublist(0, 4));
      final wave = String.fromCharCodes(wav.sublist(8, 12));
      expect(riff, 'RIFF');
      expect(wave, 'WAVE');
      final bd = ByteData.sublistView(wav);
      expect(bd.getUint16(22, Endian.little), 1);
      expect(bd.getUint16(34, Endian.little), 16);
    });
  });
}

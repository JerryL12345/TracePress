# TracePress

**A dual-path compressor that learns editable settings from a reference.**

MATLAB Audio Toolbox · stereo and mono · [中文快速上手](QUICKSTART.zh-CN.md)

A snare can trigger enough compression to pull down the hi-hats that follow it. Shorten the release and the snare body changes too. TracePress lets you blend two gain envelopes with different recovery times. Start with a reference you like, see what a second path contributes and adjust the result by ear.

Originally developed by **Jiarui Liang** for the 2026 AES MATLAB Plugin Hackathon. This is the post-competition 3.1.0 source edition.

![Measured gain envelopes of A, B and their linear blend on two seconds of the listening groove](envelopes.svg)

## Hear the difference

Download the whole project. Keep the `+tpkit` folder next to the two classes. Open the project root in MATLAB with Audio Toolbox and run this in the **MATLAB Command Window**.

```matlab
TracePress.demo()
```

The demo fits a synthetic target, applies the selected model and opens a **paused** monitor. It uses a built-in groove and needs no external audio files. Fitting and rendering may take a moment.

1. Press **Play** and enable **Loop**. Compare **Dry** with **Output** on the snare and the following hats.
2. At fixed volume, switch from **Single null** to **Fit null**. A quieter residual means a closer match to the reference. Both taps play half the difference before the same monitoring attenuation. Do not turn the monitor up to chase a quiet residual.
3. Return to **Output**. Sweep **B mix** from 0% to 100%. Try a positive **Space** value and listen to the cymbal tails.

The null buttons require a time-aligned reference. Single null also needs a distinct single-path comparison. The editable fit can change while the baseline stays fixed.

### Render a 30-second comparison

Run [`renderDemo()`](renderDemo.m) to write `TracePress-AB.wav`. Every six seconds the same groove returns with a different treatment. All five excerpts are matched by broadband RMS for listening. The residual measurements use the original levels.

| Start | 0 s | 6 s | 12 s | 18 s | 24 s |
| --- | --- | --- | --- | --- | --- |
| Audio | Dry | Best single path | Synthetic reference | Learned fit | Fit with Space +100%, Anchor 160 Hz |

Compare the third and fourth passes for the accuracy of the fit. The last pass deliberately changes the image.

## Choose an entry point

| Goal | MATLAB |
| --- | --- |
| Edit drums without fitting | `TracePress.live(TracePress.smashKit())` |
| Learn from an effect or WAV pair | `TracePress.studio()` |
| Inspect fit quality without playback | `[p,r] = TracePress.example(); disp([r.SingleValidationRMSE_dB r.ValidationRMSE_dB])` |
| Process a mono track | `audioTestBench(TracePressMono)` |
| Reuse a learned fit in mono | `[p,r] = TracePress.example(); m = p.asMono(); audioTestBench(m)` |
| Recall a saved JSON preset | `p = TracePress.loadPreset('kit.json'); TracePress.live(p)` |
| See the controls to copy into Logic | `TracePress.logic(p)` |

### Learn from a reference

In Studio, **Load plugin** opens a compatible stereo effect. Set its parameters, then choose **Learn plugin**. Leave **Open monitor after capture** enabled to audition the fitted settings immediately. **Save edits** in Live stores your current controls. **Save preset** in Studio stores the original fit.

For a DAW print, use **Save dry probe**, render through the compressor at 48 kHz without fades, normalization or other effects, then **Capture wet WAV**. Keep the calibration signal muted at the speakers. To compare music, choose **Music WAV** and supply an aligned pair. The following calls also work offline.

```matlab
TracePress.makeProbe('dry.wav')
% Render dry.wav through the reference to obtain wet.wav.
[p,r] = TracePress.capture('wet.wav','dry.wav');
disp(r.Selected)
TracePress.logic(p)
```

## Controls

| Control | What changes |
| --- | --- |
| Threshold, Ratio, Knee | Level where gain reduction starts, its slope and how gently it begins. |
| A / B attack and release | Set each response independently. A starts fast and B starts slow. Either can be faster. |
| B mix (`Memory`) | Blend the two linear gains. 0% is A, 100% is B. Both endpoints are compressed. |
| Detector / Circuit | Peak or RMS detection. Feedforward reads the input. Feedback uses the previous untrimmed gain of each path. |
| Channels (`Independent`) | Linked applies the same gain to both sides. Dual mono reacts independently and can move the stereo image. |
| Linked by (`MeanLink`) | Maximum follows the louder channel. Mean uses the two magnitudes' average. Ignored in dual mono. |
| Space / Anchor | Positive Space widens eligible stereo detail, negative narrows it, zero leaves width unchanged. Higher Anchor keeps more bass out of the width stage. |
| Output trim / Listen | Match loudness with trim. Removed auditions what processing took away before trim. Return to Output before printing. |

## How it works

- **[Capture](+tpkit/capture.m)** fits stepped levels and bursts, then compares model errors on a reserved phrase. A separate asymmetric passage tests stereo linking. The listening groove is outside the fitting data. A reference with saturation, lookahead, filtering or time-varying processing can leave a substantial residual.
- **[DSP](+tpkit/processBlock.m)** blends two gain envelopes and smooths changes in the controls. The [named state](+tpkit/initialState.m) is local to each instance. Mono skips the spatial stage.
- **Space** uses the gain difference to modulate high-passed Side. A short-term Mid/Side predictor suppresses widening of fixed pans. Opposite shifts on L and R preserve the compressed mono sum. The guard estimates short-term power and cannot guarantee instantaneous correlation.
- **[Studio](+tpkit/studio.m)** and **[Live](+tpkit/live.m)** run in MATLAB. Generated plug-ins expose real-time controls. The learning workflow and scrolling plots stay in MATLAB. The separate Logic settings window is a manual transfer guide.

## Reproducible measurements

In [the feedback test](+tpkit/feedbackTest.m), an unseen two-second drum passage is processed by a synthetic feedback compressor and two fitted models. The residual is 20 log₁₀ of the error norm divided by the reference norm. Lower values indicate a closer waveform match.

| Controlled check | Measured in the source test |
| --- | ---: |
| Single-path residual at 48 kHz | −18.97 dB |
| Selected dual-path residual at 48 kHz | −67.02 dB |
| Peak mono fold-down error in the Space test | 2.78 × 10⁻¹⁷ |
| Mono vs duplicated stereo, maximum sample difference at five rates | 0 |

The feedback target belongs to the same model family. The demo uses a different feedforward target. These controlled results do not establish performance on commercial effects or listener preferences.

## Validate and build

```matlab
report = TracePress.verify();       % source tests and supported host checks
fit = TracePress.feedbackTest();    % held-out synthetic test, no playback
report = TracePress.verify(true);   % also export and loop back both VST3s
```

The [verification suite](+tpkit/verifyPlugins.m) covers five rates from 32 to 192 kHz, changing block sizes, twelve stereo modes, mono parity, reset, single precision, reconstruction and spatial fold-down. Native validation in this suite targets desktop MATLAB on macOS or Windows with a supported compiler. See `report.Mono` for the 1-in / 1-out edition.

For Logic Pro, build the AU targets on macOS in MATLAB.

```matlab
generateAudioPlugin('-au','TracePress')
generateAudioPlugin('-au','TracePressMono')
```

The original stereo artwork retains its v3.0 marking. The plug-in metadata and `TracePress.panelInfo()` identify version 3.1.0.

**Verification status for 3.1.0** — The source checks and simulated listening controls were exercised in GNU Octave 9.4 with test doubles for the MATLAB host and audio device. The stereo regression against the original entry matched sample for sample across the tested automation changes. Single-channel output matched duplicated stereo at all five tested rates. Native MATLAB, MEX, AU, VST3 and Logic validation of this revision is still pending. No compiled binaries are distributed here.

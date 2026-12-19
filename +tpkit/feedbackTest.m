function report = feedbackTest()
% Same-family identification check. Only the recorded signal enters
% tpkit.capture. The example target uses the sample-by-sample feedback loop
% while the solver approximates each soft knee in continuous time.
[probe,fs] = tpkit.DemoAudio.probe();
target = TracePress;
target.Feedback = true;
setSampleRate(target,fs);
reset(target);
fprintf('Capturing a synthetic dual-path feedback compressor at 48 kHz.\n');
wet = process(target,probe);
[fitted,r] = tpkit.capture(probe,wet,fs);
singlePath = tpkit.Preset.apply(r.OnePath);
[x,~] = tpkit.DemoAudio.groove();
x = x(1:2*fs,:);
setSampleRate(fitted,fs);
setSampleRate(singlePath,fs);
reset(target);
reset(fitted);
reset(singlePath);
reference = process(target,x);
one = process(singlePath,x);
selected = process(fitted,x);
refNorm = max(norm(reference(:)),1e-15);
errorDb = @(y) 20*log10(max(1e-15,norm(y(:)-reference(:))/refNorm));
report = struct('Selected',r.Selected,'Feedback',fitted.Feedback, ...
    'Knee_dB',fitted.Knee,'ValidationRMSE_dB',r.ValidationRMSE_dB, ...
    'SingleResidual_dB',errorDb(one),'SelectedResidual_dB',errorDb(selected));
fprintf('Two seconds of unseen drums, residual relative to reference. Lower is better.\n');
fprintf('Single %.2f dB, selected %.2f dB. %s, feedback %d, knee %.2f dB.\n', ...
    report.SingleResidual_dB,report.SelectedResidual_dB,r.Selected, ...
    fitted.Feedback,fitted.Knee);
end

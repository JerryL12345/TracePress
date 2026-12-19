function report = spaceTest()
% Use actual process() calls with no gain reduction to isolate imaging.
fs = 48000;
t = (0:7679).'/fs;
m = .38*sin(2*pi*850*t);
s = .14*sin(2*pi*3400*t);
bass = .48*sin(2*pi*40*t);
p = TracePress;
setSampleRate(p,fs);
p.Ratio = 1;
p.Anchor = 160;
p.Space = 100;
tail = (3841:7680).';
peak = zeros(1,4);
change = zeros(1,4);
fold = 0;
for k=1:4
    switch k
        case 1, x = [m zeros(size(m))];      % Hard left
        case 2, x = [m .35*m];              % Fixed pan
        case 3, x = [m+s m-s];              % Independent stereo detail
        otherwise, x = [bass+s bass-s];     % Mono bass, opposed highs
    end
    reset(p);
    y = process(p,x);
    peak(k) = max(abs(y(:)-x(:)));
    change(k) = 20*log10(norm(y(tail,1)-y(tail,2))/norm(x(tail,1)-x(tail,2)));
    fold = max(fold,max(abs(mean(y-x,2))));
end
report = struct('HardLeftPeakError',peak(1),'FixedPanPeakError',peak(2), ...
    'StereoSideChange_dB',change(3),'OpposedHighsChange_dB',change(4), ...
    'MaxMonoError',fold);
fprintf('Space +100%% at 1:1, Anchor 160 Hz. Peak error for hard left %.3g, fixed pan %.3g.\n', ...
    peak(1),peak(2));
fprintf('Side level change for stereo detail %+.3f dB, opposed highs over bass %+.3f dB. Mono error %.3g.\n', ...
    change(3),change(4),fold);
assert(max(peak(1:2))<1e-10 && fold<1e-12,'Check panning and mono fold-down.');
assert(change(3)>1.8 && change(3)<2.1 && abs(change(4))<.05, ...
    'Check stereo detail and upper-band power tracking.');
end

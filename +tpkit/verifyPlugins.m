function report = verifyPlugins(buildVST3)
%VERIFYPLUGINS Exercise the stereo and mono processors without hardware.
%   TracePress.verify() runs the source tests, then the MATLAB and MEX
%   benches for each plug-in on Windows or macOS with a supported compiler.
%   TracePress.verify(true) also builds and checks both VST3s at 48 kHz.
%   The top-level measurements describe TracePress. See report.Mono for
%   TracePressMono, including comparisons with duplicated stereo inputs.

if nargin == 0
    buildVST3 = false;
end
validateattributes(buildVST3, {'logical'}, {'scalar'});
source = which('TracePress');
assert(~isempty(source), 'Open the folder containing TracePress.m and retry.');
monoSource = which('TracePressMono');
assert(~isempty(monoSource) && strcmp(fileparts(source),fileparts(monoSource)), ...
    'Keep TracePress.m and TracePressMono.m together on the MATLAB path.');
fprintf('Testing %s and %s\n', source, monoSource);
report = struct('Source', source, 'RatesHz', [32000 44100 48000 96000 192000], ...
    'DetectorCasesPassed', 0, 'NativeHostSupported', ispc || ismac, ...
    'MaxBlockError', 0, 'MaxReconstructionError', 0, 'MaxFoldDownError', 0, ...
    'MATLABValidated', false, 'MEXValidated', false, ...
    'VST3Path', '', 'VST3MaxSampleError', NaN);

report.Mono = struct('Source', monoSource, 'RatesHz', report.RatesHz, ...
    'MaxStereoError', 0, 'MaxGainError', 0, 'MaxBlockError', 0, ...
    'MATLABValidated', false, 'MEXValidated', false, ...
    'VST3Path', '', 'VST3MaxSampleError', NaN);
for fs = report.RatesHz
    [blockError, reconstructionError, foldDownError] = checkSource(fs);
    report.MaxFoldDownError = max(report.MaxFoldDownError, foldDownError);
    report.MaxBlockError = max(report.MaxBlockError, blockError);
    report.MaxReconstructionError = max(report.MaxReconstructionError, reconstructionError);
    [audio, gain, blocks] = checkMono(fs);
    report.Mono.MaxStereoError = max(report.Mono.MaxStereoError, audio);
    report.Mono.MaxGainError = max(report.Mono.MaxGainError, gain);
    report.Mono.MaxBlockError = max(report.Mono.MaxBlockError, blocks);
end
report.DetectorCasesPassed = checkModes();
report.Space = tpkit.spaceTest();
fprintf('Mono vs duplicated stereo: audio %.3g, gain traces %.3g. Mono block error %.3g.\n', ...
    report.Mono.MaxStereoError, report.Mono.MaxGainError, report.Mono.MaxBlockError);
fprintf('Peak spatial mono fold-down error %.3g.\n',report.MaxFoldDownError);
fprintf('Source passed at %d rates. Peak block error %.3g, reconstruction error %.3g.\n', ...
    numel(report.RatesHz), report.MaxBlockError, report.MaxReconstructionError);
fprintf('Checked %d detector, feedback and stereo link combinations at 48 kHz.\n', ...
    report.DetectorCasesPassed);

if ~report.NativeHostSupported
    message = 'MathWorks validation and VST3 loopback require desktop MATLAB on Windows or macOS.';
    if buildVST3
        error('TracePress:UnsupportedBuildHost', '%s', message);
    end
    warning('TracePress:NativeChecksSkipped', '%s', message);
    return
end

% The validator may write testbench_TracePress.m and a MEX into pwd.
% A unique working folder protects existing test benches and older builds.
if buildVST3
    work = tempname(fileparts(source));
else
    work = tempname;
end
[created, reason] = mkdir(work);
assert(created, 'Could not create the validation folder. %s', reason);
oldFolder = pwd;
oldPath = path;
restore = onCleanup(@() restoreSession(oldFolder, oldPath)); %#ok<NASGU>
addpath(fileparts(source), '-begin');
cd(work);
fprintf('Validation folder for diagnostics or export\n%s\n', work);
report = checkHost(report, work, 'TracePress', 2, buildVST3);
report.Mono = checkHost(report.Mono, work, 'TracePressMono', 1, buildVST3);
end

function result = checkHost(result, work, name, channels, buildVST3)
validateAudioPlugin('-nomex', name);
result.MATLABValidated = true;
validateAudioPlugin(name);
result.MEXValidated = true;
if buildVST3
    % The host-facing name can differ from the MATLAB class name.
    target = fullfile(work,name);
    [created,reason] = mkdir(target);
    assert(created,'Could not create %s. %s',target,reason);
    generateAudioPlugin('-vst3', '-outdir', target, name);
    builds = dir(fullfile(target,'*.vst3'));
    assert(isscalar(builds), 'Expected one generated VST3 in %s.',target);
    binary = fullfile(target,builds.name);
    result.VST3MaxSampleError = compareHostedPlugin(binary, feval(name), channels);
    result.VST3Path = binary;
    fprintf('%s VST3 loopback passed at 48 kHz. Maximum sample error %.3g.\n%s\n', ...
        name, result.VST3MaxSampleError, binary);
end
end

function [audioError, gainError, blockError] = checkMono(fs)
% Transfer a non-default patch. A centred stereo source should match a
% mono instance in both audio and A/B/mixed gain traces, even with Space.
stereo = TracePress;
stereo.Threshold = -24;
stereo.Ratio = 3.5;
stereo.Attack = 1.5;
stereo.BodyAttack = 13;
stereo.Trim = 1;
stereo.Memory = 37;
stereo.Space = 80;
stereo.RMS = fs>=48000;
stereo.Feedback = fs==44100 || fs==96000;
mono = stereo.asMono();
setSampleRate(stereo,fs);
setSampleRate(mono,fs);
reset(stereo);
reset(mono);
sizes = [1 63 511 0 128 257 1024 65];
tone = testSignal(fs,sum(sizes));
x = tone(:,1);
[y, traces] = inspect(stereo,[x x]);
[one, gains] = inspect(mono,x);
assert(isequal(size(one),size(x)) && isequal(size(gains),size(traces)) && ...
    all(isfinite(one)) && all(isfinite(gains(:))), 'Invalid mono inspection at %d Hz.',fs);
audioError = max(max(abs(y-[one one])));
gainError = max(abs(gains(:)-traces(:)));
assert(audioError<1e-9 && gainError<1e-9, ...
    'Mono and duplicated stereo disagree at %d Hz.',fs);

% Compare inspect against process after reset. An empty callback while
% audio is active should preserve both the input shape and detector state.
reset(mono);
blocked = zeros(size(x));
first = 1;
for count = sizes
    if count==0
        empty = process(mono,zeros(0,1,'single'));
        assert(isequal(size(empty),[0 1]) && isa(empty,'single'), ...
            'Invalid empty mono block at %d Hz.',fs);
    else
        rows = first:first+count-1;
        blocked(rows,:) = process(mono,x(rows,:));
        first = first+count;
    end
end
blockError = max(abs(blocked-one));
assert(first==numel(x)+1 && blockError<1e-9, ...
    'Mono reset, callback partition or inspection mismatch at %d Hz.',fs);
reset(mono);
samples = process(mono,single(x));
assert(isa(samples,'single') && isequal(size(samples),size(x)) && ...
    max(abs(double(samples)-one))<1e-5, 'Mono precision mismatch at %d Hz.',fs);
end

function [blockError, reconstructionError, foldDownError] = checkSource(fs)
p = TracePress;
setSampleRate(p, fs);
reset(p);
x = testSignal(fs, 6143);
reference = process(p, x);
assert(isequal(size(reference), size(x)) && all(isfinite(reference(:))), ...
    'Invalid source output at %d Hz.', fs);
assert(max(abs(reference(:) - x(:))) > .01, 'Factory preset inactive at %d Hz.', fs);

reset(p);
sizes = [1 7 63 128 257 511];
first = 1;
k = 1;
y = zeros(size(x));
while first <= size(x, 1)
    last = min(first + sizes(k) - 1, size(x, 1));
    y(first:last, :) = process(p, x(first:last, :));
    k = mod(k, numel(sizes)) + 1;
    first = last + 1;
end
blockError = max(abs(y(:) - reference(:)));
assert(blockError < 1e-9, 'Callback partition changed output at %d Hz.', fs);

% The removed signal and untrimmed output must reconstruct the input.
p.Delta = true;
reset(p);
removed = process(p, x);
untrimmed = reference / 10^(p.Trim / 20);
reconstructionError = max(abs(removed(:) + untrimmed(:) - x(:)));
assert(reconstructionError < 1e-9, 'Difference monitor mismatch at %d Hz.', fs);

% Exercise both signs of Space, the anchor limits, and monitor polarity.
foldDownError = 0;
for amount = [-100 100]
    p.Space = amount;
    p.Anchor = 190+1.3*amount;
    p.Delta = false;
    reset(p);
    spatial = process(p,x);
    assert(max(abs(spatial(:)-reference(:)))>1e-5,'Space inactive at %d Hz.',fs);
    foldDownError = max(foldDownError,max(abs(mean(spatial-reference,2))));
    assert(foldDownError<1e-9,'Space changed the mono sum at %d Hz.',fs);
    p.Delta = true;
    reset(p);
    removed = process(p,x);
    residual = removed + spatial/10^(p.Trim/20) - x;
    reconstructionError = max(reconstructionError,max(abs(residual(:))));
    assert(reconstructionError<1e-9,'Spatial monitor mismatch at %d Hz.',fs);
end
p.Space = 0;
p.Delta = false;
p.Ratio = 1;
p.Trim = 0;
reset(p);
unity = process(p, single(x));
assert(isequal(unity, single(x)) && isa(unity, 'single'), ...
    'Unity or sample type mismatch at %d Hz.', fs);
end

function count = checkModes()
% Start each trial from cold state. A single stereo gain should preserve
% the channel ratio even when the detector averages the channel levels.
fs = 48000;
p = TracePress;
setSampleRate(p, fs);
tone = testSignal(fs, 4800);
x = [tone(:, 1), -.25 * tone(:, 1)];
count = 0;
for useRMS = [false true]
    for useFeedback = [false true]
        for link = 0:2
            useMean = link==1;
            p.Independent = link==2;
            p.RMS = useRMS;
            p.Feedback = useFeedback;
            p.MeanLink = useMean;
            reset(p);
            y = process(p, x);
            assert(isequal(size(y), size(x)) && all(isfinite(y(:))), ...
                'Invalid render for RMS=%d Feedback=%d MeanLink=%d.', ...
                useRMS, useFeedback, useMean);
            if p.Independent
                reset(p);
                solo = process(p, [x(:,2) x(:,2)]);
                assert(max(abs(y(:,2)-solo(:,2)))<1e-9, 'Leak across independent channels.');
                assert(max(abs(y(:,2)+.25*y(:,1)))>.001, 'Dual mono unexpectedly linked.');
            else
                assert(max(abs(y(:, 2) + .25 * y(:, 1))) < 1e-9, ...
                    'Stereo image moved for RMS=%d Feedback=%d MeanLink=%d.', ...
                    useRMS, useFeedback, useMean);
            end
            assert(max(abs(y(:) - x(:))) > .01, ...
                'Inactive dynamics for RMS=%d Feedback=%d MeanLink=%d.', ...
                useRMS, useFeedback, useMean);
            count = count + 1;
        end
    end
end
end

function peakError = compareHostedPlugin(binary, source, channels)
% Fresh instances start at their factory settings. Match the host frame
% size and precision exactly. There is no delay fitting or gain correction.
fs = 48000;
native = loadAudioPlugin(binary);
setSampleRate(native, fs);
setSampleRate(source, fs);
reset(source);
blockSize = 256;
% Quantize once to the common float32 grid. Both entry points receive the
% same values via the default double-precision MATLAB stream interface.
x = double(single(testSignal(fs, 96 * blockSize)));
x = x(:,1:channels);
peakError = 0;
for first = 1:blockSize:size(x, 1)
    frame = x(first:first + blockSize - 1, :);
    expected = process(source, frame);
    actual = process(native, frame);
    assert(isequal(size(actual), size(expected)) && all(isfinite(actual(:))), ...
        'Invalid VST3 output in the frame starting at sample %d.', first);
    difference = double(actual(:)) - double(expected(:));
    peakError = max(peakError, max(abs(difference)));
end
assert(peakError < 1e-4, 'VST3 peak sample error %.6g exceeds tolerance.', peakError);
end

function x = testSignal(fs, count)
% Unequal stereo transients and a stepped 1 kHz tone with a quiet tail.
n = (0:count - 1).';
t = n / fs;
level = .02 + .72 * (n >= .05 * count & n < .58 * count);
left = level .* sin(2 * pi * 1000 * t);
right = .6 * level .* sin(2 * pi * 613 * t);
right(1:521:end) = .91;
x = [left right];
end

function restoreSession(folder, searchPath)
cd(folder);
path(searchPath);
end

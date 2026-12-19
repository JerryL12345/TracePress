function [p,r] = capture(dry,wet,fs)
% Fit on the mono passage, select topology on a reserved pattern, and infer
% stereo linking on the final asymmetric passage. No evaluation music enters.
dryCount = size(dry,1);
assert(any(dryCount==[419568 515568]),'Use an unedited TracePress calibration file.');
[delay,first,count,correlation] = tpAlign(dry(:,1),wet(:,1),fs);
amp = abs(dry);
edges = [1;find(any(abs(diff(amp,1,1))>1e-5,2))+1];
assert(numel(edges)==42+8*(dryCount>419568) && min(amp(:,1))>0, ...
    'Use the original stepped probe and export it without fades.');
times = (first:round(.002*fs):first+count-1).';
hasStereo = size(dry,2)==2 && size(wet,2)==2 && numel(edges)>42;
if ~hasStereo
    times = times(times<=419568);
end
if hasStereo
    projected = sum(wet(times+delay,:).*dry(times,:),2)./sum(dry(times,:).^2,2);
else
    projected = mean(wet(times+delay,:),2)./dry(times,1);
end
assert(mean(projected>0)>.98,'Check wet print alignment, routing and polarity.');
observed = 20*log10(max(1e-8,projected));
segment = ones(size(times));
for j=2:numel(edges)
    segment = segment+(times>=edges(j));
end
training = segment<=34;
validation = segment>=35 & segment<=42;
stereo = segment>42;
assert(nnz(validation)>150 && nnz(training)>1000,'The print is missing calibration material.');
design = struct('Levels',max(amp(edges,:),[],2),'Frames',diff([edges;dryCount+1]), ...
    'Segment',segment,'Offset',times-edges(segment)+1,'Rate',fs);
design.Left = amp(edges,1);
design.Right = amp(edges,end);
design.StereoDelta = 0;
if hasStereo
    gainLR = wet(times(stereo)+delay,:)./dry(times(stereo),:);
    ratioDb = 20*log10(max(1e-8,abs(gainLR)));
    design.StereoDelta = std(ratioDb(:,1)-ratioDb(:,2));
end
trainDesign = design;
trainDesign.Levels = design.Levels(1:34);
trainDesign.Frames = design.Frames(1:34);
trainDesign.Segment = segment(training);
trainDesign.Offset = design.Offset(training);
truth = observed(training);
% Start with the simplest useful model and spend work on alternatives only
% when the data can distinguish them. Fit costs use training samples alone.
a = tpFitSingle(trainDesign,truth,false);
a = tpScore(a,design,observed,training,validation);
bestSingle = a;
candidates = a;
if a.Training>.006
    b = tpFitSingle(trainDesign,truth,true);
    b = tpScore(b,design,observed,training,validation);
    candidates(end+1) = b;
    if b.Training+b.Validation<a.Training+a.Validation
        bestSingle = b;
    end
end
best = bestSingle;
if best.Training>.016
    for mode=0:1
        if best.Training<.004, break; end
        seed = candidates(mode+1);
        dual = tpFitDual(trainDesign,truth,seed);
        dual = tpScore(dual,design,observed,training,validation);
        candidates(end+1) = dual;
        if dual.Training+.012<bestSingle.Training && dual.Validation+.012<bestSingle.Validation ...
                && dual.Training+dual.Validation<best.Training+best.Validation
            best = dual;
        end
    end
end
if best.Training>.006
    dualSeeds = candidates(3:end);
    for mode=0:1
        loop = tpFitLoop(trainDesign,truth,candidates(mode+1));
        loop = tpScore(loop,design,observed,training,validation);
        candidates(end+1) = loop;
        if loop.Training+loop.Validation+.002<bestSingle.Training+bestSingle.Validation
            bestSingle = loop;
        end
        if loop.Training+loop.Validation+.002<best.Training+best.Validation
            best = loop;
        end
    end
    % Start from the hard feedback singles and the feedforward pairs.
    % Keep the simpler fit unless both training and reserved errors fall.
    loopSeeds = [candidates(end-1:end) dualSeeds];
    for k=1:numel(loopSeeds)
        seed = loopSeeds(k);
        if best.Training<=.006, break; end
        model = tpRefineLoop(trainDesign,truth,seed.Settings);
        trial = tpScore(model,design,observed,training,validation);
        candidates(end+1) = trial;
        if model.Memory==0 && trial.Training+.002<bestSingle.Training && ...
                trial.Validation+.002<bestSingle.Validation
            bestSingle = trial;
        end
        if trial.Training+.002<best.Training && trial.Validation+.002<best.Validation
            best = trial;
        end
    end
end
if best.Settings.Memory>0 && (best.Training+.012>=bestSingle.Training || ...
        best.Validation+.012>=bestSingle.Validation)
    best = bestSingle;
end
meanDesign = design;
meanDesign.Levels = mean(amp(edges,:),2);
[best,linkKnown] = tpChooseLink(best,design,meanDesign,observed,stereo);
bestSingle = tpChooseLink(bestSingle,design,meanDesign,observed,stereo);
s = best.Settings;
p = tpkit.Preset.apply(s);
predicted = tpPrediction(s,design,meanDesign);
baseline = tpPrediction(bestSingle.Settings,design,meanDesign);
selected = 'A';
if s.Memory>0, selected='A+B'; end
twoPathError = NaN;
for j=1:numel(candidates)
    if candidates(j).Settings.Memory>0
        if isnan(twoPathError) || candidates(j).Validation<twoPathError
            twoPathError = candidates(j).Validation;
        end
    end
end
r = struct('Selected',selected,'DelaySamples',delay,'PilotCorrelation',correlation, ...
    'TrainingRMSE_dB',best.Training,'ValidationRMSE_dB',best.Validation, ...
    'SingleValidationRMSE_dB',bestSingle.Validation,'ParallelValidationRMSE_dB',twoPathError, ...
    'TrainingObservations',nnz(training),'ValidationObservations',nnz(validation), ...
    'LinkIdentified',linkKnown,'Settings',s,'OnePath',bestSingle.Settings, ...
    'SingleSettings',tpControls(bestSingle.Settings));
r.Probe = struct('Time',(times-1)/fs,'Measured',observed,'Fitted',predicted,'Single',baseline, ...
    'ValidationStart',(edges(35)-1)/fs,'StereoStart',419568/fs);
end

function [delay,first,count,quality] = tpAlign(dry,wet,fs)
n = round(.12*fs);
offset = round(.30*fs);
limit = round(.25*fs);
assert(numel(wet)>=offset-limit+n,'The calibration print is too short.');
pilot = dry(offset+(1:n));
region = wet(offset-limit+1:min(numel(wet),offset+n+limit));
fftSize = 2^nextpow2(numel(region)+n-1);
corr = real(ifft(fft(region,fftSize).*fft(flipud(pilot),fftSize)));
energy = [0;cumsum(region.^2)];
power = energy(n+1:end)-energy(1:end-n);
[quality,index] = max(corr(n:numel(region))./sqrt(max(power*sum(pilot.^2),1e-30)));
quality = min(1,quality);
assert(quality>=.80,'Cannot align the probe. Check polarity, sample rate and export settings.');
delay = index-1-limit;
first = 1+max(0,-delay);
count = min(numel(dry)-first+1,numel(wet)-max(0,delay));
assert(count>=numel(dry)-first+1-round(.26*fs),'The wet print ends too soon.');
end

function s = tpSettings(params,useRMS,feedback,knee)
s = struct('Threshold',params(1),'Ratio',min(20,max(1,params(2))), ...
    'Attack',min(150,max(.2,params(3))),'Release',min(1000,max(5,params(4))), ...
    'BodyAttack',min(300,max(.2,params(5))),'BodyRelease',min(2000,max(5,params(6))), ...
    'Memory',min(100,max(0,params(7))),'Trim',params(8),'RMS',logical(useRMS), ...
    'Feedback',logical(feedback),'MeanLink',false,'Independent',false,'Knee',knee, ...
    'Space',0,'Anchor',130);
end

function controls = tpControls(s)
controls = [s.Threshold s.Ratio s.Attack s.Release s.BodyAttack s.BodyRelease s.Memory s.Trim];
end

function choice = tpScore(s,design,observed,training,validation)
error = tpPrediction(s,design,design)-observed;
choice = struct('Settings',s,'Training',sqrt(mean(error(training).^2)), ...
    'Validation',sqrt(mean(error(validation).^2)));
end

function [choice,known] = tpChooseLink(choice,peakModel,meanModel,observed,stereo)
known = false;
if nnz(stereo)<50, return; end
s = choice.Settings;
maximum = tpPrediction(s,peakModel,peakModel);
average = tpPrediction(s,meanModel,meanModel);
a = sqrt(mean((maximum(stereo)-observed(stereo)).^2));
b = sqrt(mean((average(stereo)-observed(stereo)).^2));
known = abs(a-b)>.04;
choice.Settings.MeanLink = known && b<a;
% A genuine independent processor changes the *relative* channel gain.
% Require both that evidence and a better fit to the asymmetric sequence.
if peakModel.StereoDelta>.12
    s.Independent = true;
    separate = tpPrediction(s,peakModel,meanModel);
    c = sqrt(mean((separate(stereo)-observed(stereo)).^2));
    if c+.012<min(a,b)
        choice.Settings = s;
        known = true;
    end
end
end

function y = tpPrediction(s,peakModel,meanModel)
data = peakModel;
if s.MeanLink, data=meanModel; end
if s.Independent
    l = data; l.Levels = data.Left;
    r = data; r.Levels = data.Right;
    wl = data.Left(data.Segment).^2;
    wr = data.Right(data.Segment).^2;
    y = 20*log10((wl.*10.^(tpLanePrediction(s,l)/20)+ ...
        wr.*10.^(tpLanePrediction(s,r)/20))./max(wl+wr,1e-20));
else
    y = tpLanePrediction(s,data);
end
end

function y = tpLanePrediction(s,data)
if s.Feedback
    y = tpLoopLane(data,s,s.Attack,s.Release);
    if s.Memory>0
        b = tpLoopLane(data,s,s.BodyAttack,s.BodyRelease);
        y = y+20*log10(1+(s.Memory/100)*(10.^((b-y)/20)-1));
    end
    y = y+s.Trim;
    return
end
slope = 1-1/s.Ratio;
a = tpFollower(data,s.Attack,s.Release,s.RMS);
y = -slope*tpkit.softKnee(a,s.Threshold,s.Knee);
if s.Memory>0
    b = tpFollower(data,s.BodyAttack,s.BodyRelease,s.RMS);
    gainB = 10.^(-slope*tpkit.softKnee(b,s.Threshold,s.Knee)/20);
    gainA = 10.^(y/20);
    y = 20*log10(gainA+(s.Memory/100)*(gainB-gainA));
end
y = y+s.Trim;
end

function env = tpFollower(d,attack,release,useRMS)
% Evaluate a whole stepped envelope from just one state per plateau.
level = d.Levels;
if useRMS, level=level.^2; end
poles = -1000./(d.Rate*[release attack]);
before = zeros(size(level));
rate = zeros(size(level));
last = 0;
for j=1:numel(level)
    before(j) = last;
    rate(j) = poles(1+(level(j)>last));
    last = level(j)+(last-level(j))*exp(rate(j)*d.Frames(j));
end
index = d.Segment;
env = level(index)+(before(index)-level(index)).*exp(rate(index).*d.Offset);
if useRMS, env=sqrt(max(env,0)); end
end

function gainDb = tpFeedbackCurve(d,threshold,ratio,attack,release,useRMS)
% Closed-form continuous-time fit of one hard-knee feedback path. Below
% threshold the state is normalized detector power. Above, raising that
% state to R linearizes the feedback differential equation. A plateau may
% cross the threshold once. Playback uses genuine sample feedback instead.
power = 1+double(useRMS);
level = (d.Levels/10^(threshold/20)).^power;
rate = 1000./(d.Rate*[release attack]);
before = zeros(size(level));
decay = zeros(size(level));
crossing = inf(size(level));
after = zeros(size(level));
state = 0;
for j=1:numel(level)
    u = level(j);
    before(j) = state;
    k = rate(1+(u>state));
    high = state>1 || (state==1 && u>1);
    decay(j) = k*(1+(ratio-1)*high);
    if (u>1 && state<1) || (u<1 && state>1)
        crossing(j) = -log((1-u)/(state-u))/decay(j);
        after(j) = k*(1+(ratio-1)*(~high));
    end
    if d.Frames(j)>crossing(j)
        state = u+(1-u)*exp(-after(j)*(d.Frames(j)-crossing(j)));
    else
        state = u+(state-u)*exp(-decay(j)*d.Frames(j));
    end
end
idx = d.Segment;
z = level(idx)+(before(idx)-level(idx)).*exp(-decay(idx).*d.Offset);
passed = d.Offset>crossing(idx);
j = idx(passed);
z(passed) = level(j)+(1-level(j)).*exp(-after(j).*(d.Offset(passed)-crossing(j)));
gainDb = -(20/power)*(1-1/ratio)*log10(max(1,z));
end

function db = tpLoopLane(d,s,attack,release)
% In feedback, z=(detector/gain/threshold)^power follows a one-pole
% trajectory on each linear part of the dB curve. Use 24 chords across
% the bend. Locate crossings once per plateau, then sample all at once.
if s.Knee<1e-5
    db = tpFeedbackCurve(d,s.Threshold,s.Ratio,attack,release,s.RMS);
    return
end
n = 24;
power = 1+double(s.RMS);
ratio = s.Ratio;
width = s.Knee/ratio;
f = (0:n)'/n;
g = -.5*(ratio-1)*width*f.^2;
curve = width*(f-.5)-g;
edge = 10.^(power*curve.'/20);
m = [1;1+(ratio-1)*(f(1:n)+.5/n);ratio];
slope = 1./m-1;
bias = [0;g-slope(2:end).*curve];
level = (d.Levels/10^(s.Threshold/20)).^power;
tau = d.Rate*[release attack]/1000;
start = inf(n+2,numel(level));
delta = zeros(size(start)); piece = zeros(size(start)); rate = zeros(size(start));
z = 0;
for j=1:numel(level)
    u = level(j);
    if u>z
        crossed = find(edge>z & edge<u);
        idx = [1+sum(edge<=z) crossed+1];
    else
        crossed = fliplr(find(edge<z & edge>u));
        idx = [1+sum(edge<z) crossed];
    end
    path = [z edge(crossed)];
    k = reshape(m(idx),1,[])/tau(1+(u>z));
    t = [0 cumsum(log((u-path(1:end-1))./(u-path(2:end)))./k(1:end-1))];
    rows = 1:numel(t);
    start(rows,j) = t.';
    delta(rows,j) = path.'-u;
    piece(rows,j) = idx.';
    rate(rows,j) = k.';
    i = sum(t<=d.Frames(j));
    z = u+(path(i)-u)*exp(-k(i)*(d.Frames(j)-t(i)));
end
segment = d.Segment;
ix = (segment-1)*(n+2)+sum(start(:,segment)<=d.Offset.',1).';
z = level(segment)+delta(ix).*exp(-rate(ix).*(d.Offset-start(ix)));
db = bias(piece(ix))+slope(piece(ix)).*(20/power).*log10(max(z,1e-20));
end

function s = tpRefineLoop(d,truth,base)
% Project out output trim and solve a bounded damped least-squares problem.
% The FF dual estimate supplies effective times. Above threshold the
% feedback time constants contract by R, so undo that change for the seed.
dual = ~base.Feedback;
times = [base.Attack base.Release base.BodyAttack base.BodyRelease];
if dual, times=times*base.Ratio; end
lo = [-48 0 log(.2) log(5) 0 log(.2) log(5) 0];
hi = [0 log(20) log(150) log(1000) 18 log(300) log(2000) 1];
x = [base.Threshold log(base.Ratio) log(times(1:2)) 6 log(times(3:4)) base.Memory/100];
x = min(hi,max(lo,x));
if ~dual, x(8)=0; end
count = 5+3*dual;
lambda = .01;
[e,s] = residual(x);
for step=1:14
    J = zeros(numel(e),count);
    for j=1:count
        y = x;
        h = 1e-4;
        if x(j)+h>hi(j), h=-h; end
        y(j) = y(j)+h;
        J(:,j) = (residual(y)-e)/h;
    end
    % Diagonal damping accounts for mixed dB, log-time and blend units.
    H = J.'*J;
    grad = J.'*e;
    D = diag(max(diag(H),1e-4));
    for trial=1:6
        y = x;
        y(1:count) = x(1:count)-((H+lambda*D)\grad).';
        y = min(hi,max(lo,y));
        [e2,candidate] = residual(y);
        if sum(e2.^2)<sum(e.^2)
            lambda = max(1e-7,lambda/3);
            break
        end
        lambda = lambda*10;
    end
    if sum(e2.^2)>=sum(e.^2), break; end
    change = mean(e.^2)-mean(e2.^2);
    e = e2; x = y; s = candidate;
    if change<1e-9 || mean(e.^2)<1e-8, break; end
end
    function [r,model] = residual(v)
        model = tpSettings([v(1) exp(v([2:4 6:7])) 100*v(8) 0],base.RMS,true,v(5));
        r = tpLanePrediction(model,d)-truth;
        model.Trim = max(-12,min(12,-mean(r)));
        r = r+model.Trim;
    end
end

function [v,penalty] = tpBounds(z,lo,hi)
v = max(lo,min(hi,z));
penalty = 100*sum((z-v).^2);
end

function opt = tpSearch(n)
opt = optimset('Display','off','MaxIter',n,'MaxFunEvals',2*n, ...
    'TolX',1e-5,'TolFun',5e-10);
end

function s = tpFitSingle(d,truth,useRMS)
% Profile slope and makeup analytically. Optimize timing and threshold,
% then fit the transition width if a fixed knee leaves measurable error.
seed = [-20 log(8) log(90)];
trial = fminsearch(@loss,seed,tpSearch(190));
[best,s] = loss(trial);
if best>1e-9
    refined = fminsearch(@loss,[trial 6],tpSearch(210));
    [err,candidate] = loss(refined);
    if err<best, s=candidate; end
end
    function [cost,result] = loss(z)
        lo = [-48 log(.2) log(5) 0];
        hi = [0 log(150) log(1000) 18];
        [v,penalty] = tpBounds(z,lo(1:numel(z)),hi(1:numel(z)));
        width = 6;
        if numel(z)==4, width=v(4); end
        env = tpFollower(d,exp(v(2)),exp(v(3)),useRMS);
        curve = tpkit.softKnee(env,v(1),width);
        centered = curve-mean(curve);
        slope = min(.95,max(0,-mean(centered.*truth)/max(mean(centered.^2),1e-14)));
        trim = min(12,max(-12,mean(truth+slope*curve)));
        cost = mean((trim-slope*curve-truth).^2)+penalty;
        if nargout>1
            result = tpSettings([v(1) 1/(1-slope) exp(v(2:3)) 60 260 0 trim],useRMS,false,width);
        end
    end
end

function s = tpFitLoop(d,truth,seed)
base = seed.Settings;
ratio = max(1.4,base.Ratio);
z = [base.Threshold log(ratio) log(min(145,base.Attack*ratio)) ...
     log(min(980,base.Release*ratio))];
trial = fminsearch(@loss,z,tpSearch(270));
[~,s] = loss(trial);
    function [cost,result] = loss(z)
        [v,penalty] = tpBounds(z,[-48 0 log(.2) log(5)],[0 log(20) log(150) log(1000)]);
        c = exp(v(2:4));
        g = tpFeedbackCurve(d,v(1),c(1),c(2),c(3),base.RMS);
        trim = min(12,max(-12,mean(truth-g)));
        cost = mean((g+trim-truth).^2)+penalty;
        if nargout>1
            result = tpSettings([v(1) c 60 260 0 trim],base.RMS,true,0);
        end
    end
end

function s = tpFitDual(d,truth,seed)
base = seed.Settings;
observed = 10.^(truth/20);
a = base.Attack; b = base.Release;
first = [base.Threshold log(max(1.3,base.Ratio)) log(max(.3,.35*a)) ...
    log(max(6,.5*b)) log(min(240,max(45,4*a))) log(min(1600,max(180,3*b)))];
second = [base.Threshold log(min(20,max(2,base.Ratio*1.25))) ...
    log(max(.3,.15*a)) log(max(6,.28*b)) log(min(280,max(12,2.4*a))) ...
    log(min(1800,max(35,3.2*b)))];
trial = fminsearch(@loss,first,tpSearch(470));
if loss(trial)>1e-6
    alternative = fminsearch(@loss,second,tpSearch(470));
    if loss(alternative)<loss(trial), trial=alternative; end
end
[best,s] = loss(trial);
if best>1e-9
    adjusted = fminsearch(@loss,[trial 6],tpSearch(430));
    [err,candidate] = loss(adjusted);
    if err<best, s=candidate; end
end
    function [cost,result] = loss(z)
        lo = [-48 0 log(.2) log(5) log(.2) log(5) 0];
        hi = [0 log(20) log(150) log(1000) log(300) log(2000) 18];
        [v,penalty] = tpBounds(z,lo(1:numel(z)),hi(1:numel(z)));
        c = exp(v(2:6));
        width = 6;
        if numel(v)==7, width=v(7); end
        coefficient = -(1-1/c(1))/20;
        envA = tpFollower(d,c(2),c(3),base.RMS);
        envB = tpFollower(d,c(4),c(5),base.RMS);
        ga = 10.^(coefficient*tpkit.softKnee(envA,v(1),width));
        gb = 10.^(coefficient*tpkit.softKnee(envB,v(1),width));
        % Solve two nonnegative amplitude weights relative to observed gain.
        colA = ga./observed; colB = gb./observed;
        aa = mean(colA.^2); bb = mean(colB.^2); ab = mean(colA.*colB);
        am = mean(colA); bm = mean(colB);
        determinant = aa*bb-ab*ab;
        mix = 0;
        if determinant>1e-12*aa*bb
            wa = (am*bb-bm*ab)/determinant;
            wb = (bm*aa-am*ab)/determinant;
            if wa<=0
                mix = 1;
            elseif wb>0
                mix = wb/(wa+wb);
            end
        end
        pred = 20*log10(max(ga+mix*(gb-ga),1e-12));
        trim = max(-12,min(12,mean(truth-pred)));
        cost = mean((pred+trim-truth).^2)+penalty;
        if nargout>1
            result = tpSettings([v(1) c 100*mix trim],base.RMS,false,width);
        end
    end
end

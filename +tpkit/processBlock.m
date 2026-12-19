function [y,state,gains] = processBlock(x,fs,k,state,showTrace)
%#codegen
% The production entry never requests or populates a scope buffer.
y = zeros(size(x),'like',x);
if showTrace
    gains = zeros(size(x,1),3);
else
    gains = zeros(0,3);
end
if isempty(x), return; end
fs = max(8000,fs);
mono = size(x,2)==1;
rates = 1-exp(-1000./(fs*[k.Attack k.Release k.BodyAttack k.BodyRelease]));
targetAmount = k.Space/100;
targetCutoff = tan(pi*k.Anchor/fs);
smoothPower = 1-exp(-1000/(fs*35));
closeRate = 1-exp(-1000/(fs*2.5));
slew = 1-exp(-1000/(fs*8));
targetStrength = 1-1/k.Ratio;
targetBlend = k.Memory/100;
if ~state.initialized
    state.threshold = k.Threshold;
    state.strength = targetStrength;
    state.blend = targetBlend;
    state.trim = k.Trim;
    state.delta = k.Delta;
    state.feedback = k.Feedback;
    state.meanLink = k.MeanLink;
    state.knee = k.Knee;
    state.independent = k.Independent;
    state.space = targetAmount;
    state.cutoff = targetCutoff;
    state.initialized = true;
end

for n=1:size(x,1)
    left = double(x(n,1));
    if mono
        right = left;
    else
        right = double(x(n,2));
    end
    % The same 8 ms ramp applies to continuous controls and mode changes.
    state.threshold = state.threshold + slew*(k.Threshold-state.threshold);
    state.strength = state.strength + slew*(targetStrength-state.strength);
    state.blend = state.blend + slew*(targetBlend-state.blend);
    state.trim = state.trim + slew*(k.Trim-state.trim);
    state.delta = state.delta + slew*(k.Delta-state.delta);
    state.feedback = state.feedback + slew*(k.Feedback-state.feedback);
    state.meanLink = state.meanLink + slew*(k.MeanLink-state.meanLink);
    state.knee = state.knee + slew*(k.Knee-state.knee);
    peak = max(abs(left),abs(right));
    level = peak + state.meanLink*(.5*(abs(left)+abs(right))-peak);
    % Feed the previous untrimmed lane gain back to that lane's detector.
    % Compensate the loop slope so the steady-state ratio still reads R:1.
    loopFactor = 1-state.strength*state.feedback;
    slope = state.strength/loopFactor;
    width = state.knee*loopFactor;
    state.independent = state.independent + slew*(k.Independent-state.independent);
    state.cutoff = state.cutoff + slew*(targetCutoff-state.cutoff);
    state.space = state.space + slew*(targetAmount-state.space);
    if state.independent<1e-8, state.independent=0; end
    if state.independent>1-1e-8, state.independent=1; end
    drive = level + state.independent*(abs(left)-level);
    driveA = drive*(1+state.feedback*(state.gainA-1));
    driveB = drive*(1+state.feedback*(state.gainB-1));
    state.envelopeA = tpEnvelope(state.envelopeA,driveA,rates(1),rates(2),k.RMS,loopFactor);
    state.envelopeB = tpEnvelope(state.envelopeB,driveB,rates(3),rates(4),k.RMS,loopFactor);
    state.gainA = exp(-0.11512925464970229*slope*tpkit.softKnee(state.envelopeA,state.threshold,width));
    state.gainB = exp(-0.11512925464970229*slope*tpkit.softKnee(state.envelopeB,state.threshold,width));
    compressed = state.gainA+state.blend*(state.gainB-state.gainA);
    makeup = exp(0.11512925464970229*state.trim);
    output = compressed*makeup;
    gain = output+state.delta*((1-compressed)-output);
    if state.independent>0
        % Ease into dual mono from the current linked envelope. On the way
        % back, collapse any residual L/R state difference without a jump.
        drive = level + state.independent*(abs(right)-level);
        driveA = drive*(1+state.feedback*(state.rightGainA-1));
        driveB = drive*(1+state.feedback*(state.rightGainB-1));
        state.rightEnvelopeA = tpEnvelope(state.rightEnvelopeA,driveA,rates(1),rates(2),k.RMS,loopFactor);
        state.rightEnvelopeB = tpEnvelope(state.rightEnvelopeB,driveB,rates(3),rates(4),k.RMS,loopFactor);
        state.rightGainA = exp(-0.11512925464970229*slope*tpkit.softKnee(state.rightEnvelopeA,state.threshold,width));
        state.rightGainB = exp(-0.11512925464970229*slope*tpkit.softKnee(state.rightEnvelopeB,state.threshold,width));
        a = state.gainA+state.independent*(state.rightGainA-state.gainA);
        b = state.gainB+state.independent*(state.rightGainB-state.gainB);
        mix = a+state.blend*(b-a);
    else
        state.rightEnvelopeA = state.envelopeA; state.rightEnvelopeB = state.envelopeB;
        state.rightGainA = state.gainA; state.rightGainB = state.gainB;
        a = state.gainA; b = state.gainB; mix = compressed;
    end
    if mono
        y(n,1) = left*gain;
        if showTrace, gains(n,:) = [state.gainA state.gainB compressed]; end
        continue
    end

    w = right^2/max(left^2+right^2,1e-30);
    ga = (1-w)*state.gainA+w*a;
    gb = (1-w)*state.gainB+w*b;
    if showTrace
        if state.independent>0
            gains(n,:) = [ga gb (1-w)*compressed+w*mix];
        else
            gains(n,:) = [state.gainA state.gainB compressed];
        end
    end

    [state,shift] = stereoShift(state,left*compressed,right*mix, ...
        ga-gb,makeup,smoothPower,slew,closeRate);
    out = mix*makeup;
    y(n,1) = left*gain+shift;
    y(n,2) = right*(out+state.delta*((1-mix)-out))-shift;
end
end

function [state,shift] = stereoShift(state,leftWet,rightWet,gainDifference,makeup,smoothPower,slew,closeRate)
    % Matched TPT high passes keep a large mono kick below Anchor from
    % dominating the width decision. Keep both filters warm at Space = 0.
    mid = .5*(leftWet+rightWet);
    side = .5*(leftWet-rightWet);
    high = (side-state.sideFilter)/(1+state.cutoff);
    state.sideFilter = side-high+state.cutoff*high;
    highMid = (mid-state.midFilter)/(1+state.cutoff);
    state.midFilter = mid-highMid+state.cutoff*highMid;
    state.midPower = state.midPower + smoothPower*(highMid*highMid-state.midPower);
    state.sidePower = state.sidePower + smoothPower*(high*high-state.sidePower);
    state.crossPower = state.crossPower + smoothPower*(highMid*high-state.crossPower);

    % Faster recovery in A opens the stereo tails. For positive Space,
    % fit S = beta*M + e in the upper band with beta = E[MS]/E[M^2].
    % A fixed pan gives e = 0. Use only its power fraction as a control.
    % Subtracting beta*M from the audio could move the next centred hit.
    cue = max(-1,min(1,3*gainDifference));
    if cue>=0
        depth = 2+4*cue;
    else
        depth = 2+1.7*cue;
    end
    targetDb = state.space*depth;
    if targetDb>0
        if state.midPower>state.sidePower && state.sidePower>1e-18
            predicted = state.crossPower*(state.crossPower/state.midPower);
            weight = max(0,min(1,(state.sidePower-predicted)/state.sidePower));
            targetDb = targetDb*weight;
            % Limit the command so predicted g^2 * Ps <= Pm. Above a
            % 4:1 power ratio the largest possible boost (6 dB) fits.
            if state.midPower<4*state.sidePower
                targetDb = min(targetDb,4.342944819032518*log(state.midPower/state.sidePower));
            end
        else
            targetDb = 0;
        end
    end
    % Smooth the command, closing sooner than opening. This short-time
    % estimate is not a hard limit on instantaneous L/R correlation.
    widthRate = slew;
    if state.sideDb>0 && targetDb<state.sideDb, widthRate=closeRate; end
    state.sideDb = state.sideDb + widthRate*(targetDb-state.sideDb);
    % Equal and opposite offsets preserve the compressed mono fold-down.
    % The delta monitor subtracts the spatial shift before output trim.
    shift = high*expm1(0.11512925464970229*state.sideDb)*((1-state.delta)*makeup-state.delta);
end

function envelope = tpEnvelope(prev,level,attack,release,useRMS,limit)
step = release;
if level>prev, step=attack; end
% Bound the fastest closed-loop response at high ratios and low rates.
step = min(step,limit);
if useRMS>0.5
    envelope = sqrt((1-step)*prev*prev+step*level*level);
else
    envelope = prev+step*(level-prev);
end
if envelope<1e-15, envelope=0; end
end

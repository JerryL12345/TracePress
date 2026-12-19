function report = renderDemo(file)
% RENDERDEMO  Render 30 seconds of level-matched listening comparisons.
%    No external audio or playback hardware required. The five six-second
%    segments use the same drum loop. See README for the cue sheet.
if nargin<1, file='TracePress-AB.wav'; end
assert(~isfile(file),'Choose a new output filename to keep the previous render.');
[fit,r]=TracePress.example();
[groove,fs]=TracePress.groove();
dry=groove(1:6*fs,:);
reference=tpkit.DemoAudio.exampleReference(dry,fs);
singlePath=tpkit.Preset.apply(r.OnePath);
singleWet=render(singlePath,dry,fs);
fitted=render(fit,dry,fs);
fit.Space=100;
fit.Anchor=160;
spatial=render(fit,dry,fs);

% Compute residuals before any playback gain or fade. Use broadband RMS
% matching for listening only. A common peak scale leaves 1 dB of headroom.
errorDb=@(z) 20*log10(max(1e-15,norm(z(:)-reference(:))/norm(reference(:))));
clips={dry,singleWet,reference,fitted,spatial};
fade=round(.015*fs);
for n=1:numel(clips)
    z=clips{n};
    z(end-fade+1:end,:)=z(end-fade+1:end,:).*linspace(1,0,fade).';
    clips{n}=z/sqrt(mean(z(:).^2));
end
demo=vertcat(clips{:});
demo=demo*(10^(-1/20)/max(abs(demo(:))));
assert(all(isfinite(demo(:))) && isequal(size(demo),[30*fs 2]),'Invalid comparison render.');
audiowrite(file,demo,fs,'BitsPerSample',24);
report=struct('File',file,'Selected',r.Selected, ...
    'SingleResidual_dB',errorDb(singleWet),'FitResidual_dB',errorDb(fitted), ...
    'MaxMonoChange',max(abs(mean(spatial-fitted,2))));
end

function y=render(p,x,fs)
setSampleRate(p,fs);
reset(p);
y=process(p,x);
end

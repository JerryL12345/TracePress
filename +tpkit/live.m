function window = live(plugin,audioFile,reference,onePath)
% LIVE  Tune the same plugin instance while monitoring its two gain paths.
% tpkit.live(p) uses the built-in groove. Optional dry and reference sources
% are aligned WAV paths or audio matrices (48 kHz for a matrix dry source).
% Three synchronized four-second histories show reduction, waveform and
% RMS level. Waves are the signed stereo extrema of actual input and plugin
% output, ahead of tap selection and playback attenuation. Dual mono gain
% curves are weighted by left and right input energy. The gain bars
% show peaks over the past 50 ms. The white marks hold peaks for 800 ms.
% These readings follow the audio clock and freeze with the transport.
% Editing persists on p. Play runs to the end of the file unless Loop is on.
% A TracePressMono instance receives (L + R)/2. The reference and frozen
% comparison use the same channel layout. Playback sends mono to both ears.
if nargin<1 || isempty(plugin)
    plugin=TracePress;
end
if nargin<2 || isempty(audioFile)
    [dry,fs]=TracePress.groove();
    name='Built-in groove';
else
    [dry,fs,name]=liveReadSource(audioFile,48000);
end
hasReference=nargin>=3 && ~isempty(reference);
if hasReference
    [ref,refRate]=liveReadSource(reference,fs);
    assert(refRate==fs && size(ref,1)==size(dry,1), ...
        'Use a reference with the same sample rate, length and start as the dry source.');
else
    ref=[];
end
monoMode=isa(plugin,'TracePressMono');
if monoMode
    dry=mean(dry,2);
    if hasReference
        ref=mean(ref,2);
        ref=[ref ref];
    end
end
hasSingle=nargin>=4 && ~isempty(onePath);
if hasSingle
    assert(hasReference,'Provide an aligned reference for the single-path comparison.');
    % Render the frozen baseline once. Only the editable fit runs live.
    baseline=tpkit.Preset.apply(onePath);
    if monoMode, baseline=baseline.asMono(); end
    setSampleRate(baseline,fs);
    reset(baseline);
    singleOutput=process(baseline,dry);
    if monoMode, singleOutput=[singleOutput singleOutput]; end
else
    singleOutput=[];
end
setSampleRate(plugin,fs);
reset(plugin);
sampleCount=size(dry,1);
block=2^round(log2(fs*.021));
bin=max(1,block/8);
columns=round(4*fs/bin);
history=nan(columns,16);
times=(1-columns:0)*bin/fs;
% Reserve +12 dB for trim and a further +6 dB for side expansion. Gain is
% common to all sources for a consistent comparison while changing taps.
monitorGain=.9/max([1; max(abs(dry(:)))*10^(18/20); max(abs(ref(:))); max(abs(singleOutput(:)))]);
frozen=false;
sourceIndex=1;
monitor=1+2*double(plugin.Delta);
nulling=false;
playing=false;
busy=false;
restart=false;
looping=false;
runningDrops=0;

paper=[.065 .088 .098];
field=[.095 .125 .14];
muted=[.71 .78 .80];
white=[.95 .97 .95];
accent=[.32 .91 .76];
amber=[1 .68 .32];
lilac=[.72 .63 1];
blue=[.48 .77 1];
colors=[amber;lilac;accent;muted;accent;blue];
screen=get(0,'ScreenSize');
width=min(1024,max(864,screen(3)-72));
height=min(770,max(634,screen(4)-100));
fontScale=max(.86,min([1 width/1024 height/770]));
window=figure('Name','TracePress   /   Live monitor','NumberTitle','off', ...
    'MenuBar','none','ToolBar','none','WindowStyle','normal','Color',paper, ...
    'Units','pixels','Position',[max(8,(screen(3)-width)/2) ...
    max(18,(screen(4)-height)/2) width height],'Visible','off', ...
    'CloseRequestFcn',@closeWindow,'Tag','TracePressLive');
label('TracePress',[26 10 174 40],20,white,'left');
label('LIVE',[206 21 56 22],11,accent,'left');
label(sprintf('%s    /    %g kHz',name,fs/1000),[267 21 369 23],11,muted,'left');
clockLabel=label('Ready',[642 20 354 25],11,accent,'right');

playButton=button('Play',[28 57 91 38],@playPause);
set(playButton,'BackgroundColor',accent,'ForegroundColor',paper);
button('Restart',[125 57 90 38],@rewind);
loopButton=button('Loop off',[221 57 96 38],@changeLoop);
modes={'Output','Dry','Removed','Reference','Single'};
modeInk=[accent;white;white;blue;amber];
modeTips={'Editable compressor output','Unprocessed input', ...
    'Input minus compressed audio before output trim', ...
    'Aligned reference print','Frozen single-path fit'};
modeButtons=cell(1,3+hasReference+hasSingle);
fitNull=[]; singleNull=[];
if hasSingle
    % Adjacent, explicit residual taps avoid a hidden null on/off state.
    tabs=[337 85; 827 61; 894 102; 712 109; 428 76];
    nullRect=[621 57 85 38];
    singleNull=button('Single null',[510 57 105 38],@(~,~) chooseMonitor(5,true));
    set(singleNull,'Tag','LiveNullSingle','TooltipString', ...
        'Half the difference between the frozen single-path fit and the reference.');
elseif hasReference
    tabs=[341 122; 756 112; 874 122; 612 138];
    nullRect=[469 57 122 38];
else
    tabs=[341 215; 562 214; 782 214];
end
if hasReference
    fitNull=button('Fit null',nullRect,@(~,~) chooseMonitor(1,true));
    set(fitNull,'Tag','LiveNullFit','TooltipString', ...
        'Half the difference between the editable output and the reference. Click Output to return.');
end
for j=1:numel(modeButtons)
    modeButtons{j}=button(modes{j},[tabs(j,1) 57 tabs(j,2) 38], ...
        @(~,~) chooseMonitor(j));
    set(modeButtons{j},'TooltipString',modeTips{j});
end
gainTitle=label('GAIN REDUCTION    /    dB',[28 112 270 23],11,muted,'left');
tipLabel=label('',[298 112 414 23],10,muted,'right');
gainAxes=liveAxes([64 142 648 106],[0 12],0:3:12);
set(gainAxes,'YDir','reverse','XTickLabel',[]);

% Fixed-size RGB strips. Only the three CData arrays change at a refresh.
% Precompute their off/on faces once, independently of the DSP callback.
meterWidth=240;
meterReads=max(1,round(.05*fs/bin));
holdReads=max(meterReads,round(.8*fs/bin));
meterScale=12;
meterHeader=label('PEAK HOLD    /    0.8 s',[741 112 173 23],10,muted,'left');
meterMax=label('12 dB',[914 112 82 23],10,muted,'right');
set(meterHeader,'TooltipString','Bars show 50 ms peaks. White markers hold peaks for 800 ms.');
meterNames={'Path A','Path B','Combined'};
meters=cell(1,3);
strips=cell(1,3);
idleFaces=cell(1,3);
litFaces=cell(1,3);
slot=mod(0:meterWidth-1,10);
gap=slot>=9 | (slot==8 & mod(floor((0:meterWidth-1)/10),6)==5);
for j=1:3
    top=144+64*(j-1);
    label(meterNames{j},[741 top 127 24],12,colors(j,:),'left');
    meters{j}=label('-- dB',[871 top 125 24],12,white,'right');
    set(meters{j},'Tag',sprintf('LiveMeterValue%d',j));
    track=paper+.14*(colors(j,:)-paper);
    idleFaces{j}=barFace(track);
    litFaces{j}=barFace(colors(j,:));
    rail=axes('Parent',window,'Units','normalized','Position',bounds([742 top+30 254 14]), ...
        'Visible','off','XLim',[.5 meterWidth+.5],'YLim',[.5 10.5], ...
        'YDir','reverse','XTick',[],'YTick',[],'HitTest','off');
    strips{j}=image('Parent',rail,'CData',idleFaces{j}, ...
        'Tag',sprintf('LiveMeter%d',j),'HitTest','off');
end
% Signed min/max polygons preserve single-sample peaks in either channel.
% A shared linear scale keeps differences visible without a separate zoom.
label('WAVEFORM',[28 260 138 22],11,muted,'left');
waveInputColor=[.49 .73 .97];
waveInputText=label('Input',[164 260 76 22],10,waveInputColor,'left');
set(waveInputText,'TooltipString','Stereo minimum and maximum in each time bin.');
waveOutputText=label('Plugin out',[242 260 116 22],10,accent,'left');
set(waveOutputText,'TooltipString','Before tap selection and monitor gain. Removed changes the plugin output.');
waveStatus=label('',[360 260 239 22],10,muted,'right');
holdView=button('Freeze',[612 255 100 28],@toggleFreeze);
set(holdView,'TooltipString','Hold all charts and meters without interrupting playback.');
waveAxes=liveAxes([64 287 648 127],[-1 1],[-1 0 1]);
set(waveAxes,'XTickLabel',[],'Tag','WaveformAxes');
waveX=[times(:);flipud(times(:))];
waves=cell(1,2);
waveColors=[waveInputColor;accent];
for j=1:2
    waves{j}=patch('Parent',waveAxes,'XData',waveX,'YData',zeros(size(waveX)), ...
        'FaceColor',waveColors(j,:),'FaceAlpha',.53+.15*(j-1), ...
        'EdgeColor',waveColors(j,:),'LineWidth',.55,'HitTest','off', ...
        'Tag',sprintf('Waveform%d',j));
end
waveScale=1;
corrTitle=label('L/R CORRELATION    /    0.4 s',[741 336 255 22],10,muted,'left');
set(corrTitle,'TooltipString','L/R normalized cross-product. Negative values suggest cancellation when summed.');
corrReadout=cell(1,2);
corrNames={'Input','Plugin out'};
for j=1:2
    top=360+29*(j-1);
    label(corrNames{j},[741 top 134 23],11,waveColors(j,:),'left');
    corrReadout{j}=label('--',[878 top 118 23],11,waveColors(j,:),'right');
    set(corrReadout{j},'Tag',sprintf('Correlation%d',j));
end
label('LEVEL    /    dBFS',[28 426 215 23],11,muted,'left');
monitorName=label('Monitor',[250 426 462 22],10,accent,'right');
label('RMS    /    50 ms',[741 426 255 23],10,muted,'left');
levelNames={'Dry','Monitor','Reference'};
levelText=cell(1,2+hasReference);
for j=1:numel(levelText)
    top=453+28*(j-1);
    label(levelNames{j},[741 top 126 24],11,colors(3+j,:),'left');
    levelText{j}=label('-- dBFS',[868 top 128 24],11,colors(3+j,:),'right');
    set(levelText{j},'Tag',sprintf('LiveLevelValue%d',j));
end
chooseMonitor(monitor);
levelAxes=liveAxes([64 454 648 72],[-54 12],[-48 -24 0 12]);
set(levelAxes,'XTickLabel',{'-3 s','-2 s','-1 s','Now'});
curves=cell(1,5+hasReference);
for j=1:numel(curves)
    parent=gainAxes;
    if j>3, parent=levelAxes; end
    curves{j}=line('Parent',parent,'XData',times,'YData',history(:,j), ...
        'Color',colors(j,:),'LineWidth',1.25);
end
set(curves{3},'LineWidth',2.2);
if hasReference, set(curves{6},'LineStyle','--'); end

% Shared controls and independent detector timings. Time and ratio scales
% are logarithmic, matching the controls in the compiled processor.
keys={'Threshold','Ratio','Memory','Trim','Attack','Release','BodyAttack','BodyRelease','Knee','Space','Anchor'};
names={'Threshold','Ratio','B mix','Output trim','A attack','A release','B attack','B release','Knee','Space','Anchor'};
units={' dB','',' %',' dB',' ms',' ms',' ms',' ms',' dB',' %',' Hz'};
low=[-48 1 0 -12 .2 5 .2 5 0 -100 60];
high=[0 20 100 12 150 1000 300 2000 18 100 320];
logScale=[false true false false true true true true false false true];
ink=[white;white;accent;white;amber;amber;lilac;lilac;white;blue;blue];
slots=[0 1 3 4 5 6 7 8 2 9 14];
readouts=cell(size(keys));
for j=1:numel(keys)
    if ~isprop(plugin,keys{j}), continue; end
    left=28+196*mod(slots(j),5);
    top=562+64*floor(slots(j)/5);
    titleControl=label(names{j},[left top 97 23],10.5,ink(j,:),'left');
    readouts{j}=label('',[left+97 top 83 23],10.5,white,'right');
    value=plugin.(keys{j});
    if logScale(j)
        position=log(value/low(j))/log(high(j)/low(j));
    else
        position=(value-low(j))/(high(j)-low(j));
    end
    slider=uicontrol(window,'Style','slider','Units','normalized', ...
        'Position',bounds([left top+25 180 19]),'Value',min(1,max(0,position)), ...
        'SliderStep',[.002 .05],'BackgroundColor',field, ...
        'Callback',@(src,~) adjust(src,j));
    set(slider,'Tag',['Live' keys{j}]);
    if strcmp(keys{j},'Memory')
        set([titleControl slider readouts{j}],'TooltipString', ...
            'B mix (Memory) blends the two gain envelopes. 0% uses A only, 100% uses B only.');
    elseif strcmp(keys{j},'Space')
        set([titleControl slider],'TooltipString','Widen stereo tails with pan protection. Zero keeps the original width.');
    elseif strcmp(keys{j},'Anchor')
        set([titleControl slider],'TooltipString','Higher frequencies protect more bass from side processing.');
    end
    showValue(j,value);
end
flags={'RMS','Feedback'};
choices={'Peak','RMS';'Feedforward','Feedback'};
for j=1:numel(flags)
    if isprop(plugin,flags{j})
        button(choices{j,1+double(plugin.(flags{j}))}, ...
            [28+196*(j-1) 692 180 40],@(src,~) changeMode(src,j));
    end
end
hasDualMono=isprop(plugin,'Independent');
if isprop(plugin,'MeanLink')
    linkButton=button('Max link',[420 692 180 40],@nextLink);
    set(linkButton,'Tag','LiveLink');
    showLink();
elseif monoMode
    label('Mono    /    (L + R) / 2',[420 701 180 24],11,accent,'center');
end
saveEdits=button('Save edits',[616 692 180 40],@saveLivePreset);
set(saveEdits,'TooltipString','Pause to save edited real-time controls as a JSON preset.');
if monoMode
    set(saveEdits,'TooltipString','Save shared controls as a TracePress preset with default stereo settings.');
end
showTime('Ready');
set(window,'Visible','on');

    function b=bounds(rect)
        b=[rect(1)/1024 1-(rect(2)+rect(4))/770 rect(3)/1024 rect(4)/770];
    end

    function h=label(str,rect,sz,color,align)
        h=uicontrol(window,'Style','text','Units','normalized', ...
            'Position',bounds(rect),'String',str,'HorizontalAlignment',align, ...
            'BackgroundColor',paper,'ForegroundColor',color,'FontSize',sz*fontScale, ...
            'FontWeight','bold');
    end

    function h=button(str,rect,callback)
        h=uicontrol(window,'Style','pushbutton','Units','normalized', ...
            'Position',bounds(rect),'String',str,'FontSize',11*fontScale,'FontWeight','bold', ...
            'BackgroundColor',field,'ForegroundColor',white,'Callback',callback);
    end

    function ax=liveAxes(rect,limits,ticks)
        ax=axes('Parent',window,'Units','normalized','Position',bounds(rect), ...
            'XLim',[times(1) 0],'XTick',-3:0,'YLim',limits,'YTick',ticks, ...
            'Box','off','Color',field,'XColor',muted,'YColor',muted, ...
            'FontSize',9,'XGrid','on','YGrid','on','GridAlpha',.14,'TickLength',[0 0]);
    end

    function pixels=barFace(color)
        row=repmat(color,meterWidth,1);
        row(gap,:)=repmat(paper,nnz(gap),1);
        pixels=repmat(reshape(uint8(255*row),[1 meterWidth 3]),[10 1 1]);
    end

    function updateMeters()
        % Derive the hold directly from the existing gain history. Nothing
        % decays while paused, and restarting clears both bars and peaks.
        recent=history(max(1,end-holdReads+1):end,1:3);
        haveReadings=any(isfinite(recent(:,1)));
        recent(~isfinite(recent))=0;
        held=max(recent,[],1);
        current=max(recent(max(1,end-meterReads+1):end,:),[],1);
        for m=1:3
            pixels=idleFaces{m};
            if haveReadings
                reading=max(eps,current(m));
                txt=sprintf('%.1f dB',reading);
                lit=min(meterWidth,round(meterWidth*reading/meterScale));
                mark=min(meterWidth,round(meterWidth*held(m)/meterScale));
                if lit>0
                    pixels(:,1:lit,:)=litFaces{m}(:,1:lit,:);
                end
                if mark>0
                    pixels(:,max(1,mark-1):mark,:)=247;
                end
            else
                txt='-- dB';
            end
            set(meters{m},'String',txt);
            set(strips{m},'CData',pixels);
        end
    end

    function updateLevels()
        % The bins use a common length. Average on the power scale before
        % converting back to dB for the numeric readout beside the chart.
        for m=1:numel(levelText)
            db=history(max(1,end-meterReads+1):end,m+3);
            db=db(isfinite(db));
            if isempty(db)
                txt='-- dBFS';
            else
                value=10*log10(mean(10.^(db/10)));
                if value<=-119.95
                    txt='< -120 dBFS';
                else
                    txt=sprintf('%.1f dBFS',value);
                end
            end
            set(levelText{m},'String',txt);
        end
    end

    function updateWaves()
        % The monitor tap can be a reference or a null comparison. Keep
        % the actual plug-in output visible on the scope in either case.
        pairs=history(:,7:10);
        populated=isfinite(pairs(:,1));
        pairs(~isfinite(pairs))=0;
        peak=max(abs(pairs(:)));
        newScale=2^ceil(log2(max(1,peak)));
        if waveScale~=newScale
            waveScale=newScale;
            set(waveAxes,'YLim',waveScale*[-1 1],'YTick',waveScale*[-1 0 1]);
        end
        for idx=1:2
            set(waves{idx},'YData',[pairs(:,2*idx);flipud(pairs(:,2*idx-1))]);
            firstCol=11+3*(idx-1);
            samples=history(max(1,end-round(.4*fs/bin)+1):end,firstCol:firstCol+2);
            samples=samples(isfinite(samples(:,1)),:);
            terms=sum(samples,1);
            den=sqrt(terms(1)*terms(2));
            color=waveColors(idx,:);
            txt='--';
            if den>1e-12
                rho=max(-1,min(1,terms(3)/den));
                txt=sprintf('%+.2f',rho);
                if rho<-.05, color=amber; end
            end
            set(corrReadout{idx},'String',txt,'ForegroundColor',color);
        end
        if any(populated)
            value=max(max(abs(pairs(:,3:4))));
            color=muted;
            if value>1, color=amber; end
            set(waveStatus,'String',sprintf('4 s peak  %.1f dBFS',20*log10(max(value,1e-6))), ...
                'ForegroundColor',color);
        else
            set(waveStatus,'String','');
        end
    end

    function toggleFreeze(~,~)
        frozen=~frozen;
        if frozen
            set(holdView,'String','Unfreeze','BackgroundColor',amber,'ForegroundColor',paper);
        else
            set(holdView,'String','Freeze','BackgroundColor',field,'ForegroundColor',white);
            updateView();
        end
    end

    function saveLivePreset(~,~)
        if busy, return; end
        [file,path]=uiputfile('*.json','Save current plugin controls','TracePress_edit.json');
        if isequal(file,0), return; end
        try
            if monoMode
                % Keep the existing preset schema and exclude the listening tap.
                settings=tpkit.Preset.settings(TracePress);
                fields=fieldnames(settings);
                for n=1:numel(fields)
                    key=fields{n};
                    if isprop(plugin,key), settings.(key)=plugin.(key); end
                end
            else
                settings=tpkit.Preset.settings(plugin);
            end
            tpkit.Preset.write(fullfile(path,file),settings);
            showTime('Saved');
        catch problem
            errordlg(problem.message,'TracePress preset');
        end
    end

    function adjust(src,k)
        fraction=get(src,'Value');
        if logScale(k)
            raw=low(k)*(high(k)/low(k))^fraction;
        else
            raw=low(k)+fraction*(high(k)-low(k));
        end
        plugin.(keys{k})=min(high(k),max(low(k),raw));
        showValue(k,plugin.(keys{k}));
    end

    function showValue(k,number)
        set(readouts{k},'String',sprintf('%.3g%s',number,units{k}));
    end

    function changeMode(src,k)
        plugin.(flags{k})=~plugin.(flags{k});
        set(src,'String',choices{k,1+double(plugin.(flags{k}))});
    end

    function nextLink(~,~)
        wasIndependent=hasDualMono && plugin.Independent;
        if wasIndependent
            plugin.MeanLink=false;
            plugin.Independent=false;
        elseif plugin.MeanLink
            plugin.MeanLink=false;
            if hasDualMono, plugin.Independent=true; end
        else
            plugin.MeanLink=true;
        end
        showLink();
        % Avoid mixing linked and energy-weighted readings in one history.
        % Audio and the level chart continue without restarting the detectors.
        if wasIndependent~=(hasDualMono && plugin.Independent)
            history(:,1:3)=NaN;
            if ~frozen
                for k=1:3
                    set(curves{k},'YData',history(:,k));
                end
                updateMeters();
            end
        end
    end

    function showLink()
        titleText='GAIN REDUCTION    /    dB';
        helpText='Both channels receive the same compression gain before spatial processing.';
        if hasDualMono && plugin.Independent
            mode='Dual mono';
            linkTip='Dual mono (Independent) compresses left and right separately. Click for Max link.';
            titleText='GR / dB     Energy-weighted L/R';
            helpText='Each curve weights independent left and right gains by the input energy of each channel.';
        elseif plugin.MeanLink
            mode='Mean link';
            linkTip='Mean link uses the average of the two channel magnitudes for both gains.';
            if hasDualMono, linkTip=[linkTip ' Click for Dual mono (Independent).']; end
        else
            mode='Max link';
            linkTip='Max link uses the louder channel to control both gains. Click for Mean link.';
        end
        set(linkButton,'String',mode,'TooltipString',linkTip);
        set(gainTitle,'String',titleText,'TooltipString',helpText);
    end

    function chooseMonitor(k,isNull)
        monitor=k;
        plugin.Delta=(k==3);
        nulling=nargin>1 && isNull;
        if hasReference
            set(fitNull,'BackgroundColor',field,'ForegroundColor',amber);
        end
        if hasSingle
            set(singleNull,'BackgroundColor',field,'ForegroundColor',amber);
        end
        for m=1:numel(modeButtons)
            set(modeButtons{m},'BackgroundColor',field,'ForegroundColor',modeInk(m,:));
        end
        cue='Adjust B mix to hear the two recovery times.';
        if hasSingle
            cue='Compare Single null and Fit null at fixed volume.';
        elseif hasReference
            cue='Fit null plays the error against Reference.';
        end
        if nulling
            selected=fitNull;
            if k==5, selected=singleNull; end
            set(selected,'BackgroundColor',amber,'ForegroundColor',paper);
            set(tipLabel,'String','Quieter is closer. Keep volume fixed.','ForegroundColor',amber);
            set(monitorName,'String',['Residual    /    (' modes{k} ' - Reference) x 0.5'], ...
                'ForegroundColor',amber);
        else
            set(modeButtons{k},'BackgroundColor',modeInk(k,:),'ForegroundColor',paper);
            set(tipLabel,'String',cue,'ForegroundColor',muted);
            set(monitorName,'String',['Listening    /    ' modes{k}],'ForegroundColor',accent);
        end
    end

    function changeLoop(~,~)
        looping=~looping;
        if looping
            set(loopButton,'String','Loop on','ForegroundColor',accent);
        else
            set(loopButton,'String','Loop off','ForegroundColor',white);
        end
    end

    function rewind(~,~)
        restart=true;
        if ~busy
            rewindSource();
            redraw('Ready');
        end
    end

    function rewindSource()
        sourceIndex=1;
        reset(plugin);
        history(:)=NaN;
        if frozen, toggleFreeze([],[]); end
        restart=false;
    end

    function closeWindow(~,~)
        playing=false;
        delete(window);
    end

    function showTime(state)
        suffix='';
        if runningDrops>0
            suffix=sprintf('    /    %d lost samples',runningDrops);
        end
        set(clockLabel,'String',sprintf('%s    %.1f / %.1f s%s', ...
            state,(sourceIndex-1)/fs,sampleCount/fs,suffix));
    end

    function redraw(state)
        if ~frozen, updateView(); end
        showTime(state);
    end

    function updateView()
        for m=1:numel(curves)
            set(curves{m},'YData',history(:,m));
        end
        peaks=history(:,1:3);
        peak=max([0; peaks(isfinite(peaks))]);
        scale=max(12,6*ceil(peak/6));
        if meterScale~=scale
            meterScale=scale;
            set(meterMax,'String',sprintf('%g dB',scale));
            step=3+3*(scale>18);
            set(gainAxes,'YLim',[0 scale],'YTick',0:step:scale);
        end
        updateMeters();
        updateLevels();
        updateWaves();
    end

    function playPause(~,~)
        if busy
            playing=false;
            return
        end
        busy=true;
        playing=true;
        runningDrops=0;
        set(playButton,'String','Pause');
        set(saveEdits,'Enable','off');
        if sourceIndex>sampleCount, rewindSource(); end
        try
            liveWithWriter(fs,@runStream,@finishPlayback);
        catch problem
            if isgraphics(window)
                % A failed write can leave the detectors one block ahead of
                % the device. Restart both from the same point on retry.
                rewindSource();
                redraw('Stopped');
                set(playButton,'String','Play');
                errordlg(problem.message,'TracePress playback');
            end
        end
    end

    function finishPlayback()
        playing=false;
        busy=false;
        if isgraphics(window)
            set(playButton,'String','Play');
            set(saveEdits,'Enable','on');
            if sourceIndex>sampleCount
                redraw('Ended');
            else
                redraw('Paused');
            end
        end
    end

    function runStream(writer)
        fade=min(1,(1:block)'/(.005*fs));
        route=zeros(1,4);
        untilRefresh=0;
        while playing && isgraphics(window)
            if restart
                rewindSource();
                route=zeros(1,4);
            end
            indices=sourceIndex+(0:block-1).';
            finalBlock=~looping && indices(end)>=sampleCount;
            indices=mod(indices-1,sampleCount)+1;
            chunk=dry(indices,:);
            target=zeros(block,2);
            if hasReference, target=ref(indices,:); end
            fixed=zeros(block,2);
            if hasSingle, fixed=singleOutput(indices,:); end
            if finalBlock
                tail=(sampleCount-sourceIndex+2):block;
                chunk(tail,:)=0;
                target(tail,:)=0;
                fixed(tail,:)=0;
            end
            [output,gains]=inspect(plugin,chunk);
            if monoMode
                % Keep all taps, scope statistics and the writer stereo.
                chunk=[chunk chunk];
                output=[output output];
            end
            % Crossfade taps without ever restarting the two detectors.
            desired=double([monitor==1 || monitor==3,monitor==2,monitor==4,monitor==5]);
            if nulling
                desired(3)=-1;
                desired=.5*desired;
            end
            weights=route+fade.*(desired-route);
            route=desired;
            heard=output.*weights(:,1)+chunk.*weights(:,2)+target.*weights(:,3)+fixed.*weights(:,4);
            if looping
                % Fade only near a loop seam, without altering the detectors.
                margin=min(round(.002*fs),floor((sampleCount-1)/4));
                if margin>0
                    edge=min(indices-1,sampleCount-indices);
                    heard=heard.*min(1,edge/margin);
                end
            elseif finalBlock
                framesLeft=sampleCount-sourceIndex+1;
                heard=heard.*min(1,max(0,(framesLeft-(1:block)')/(.005*fs)));
            end
            runningDrops=runningDrops+double(writer(heard*monitorGain));
            reductions=-20*log10(max(1e-9,gains));
            group=reshape(reductions,bin,[],3);
            values=reshape(max(group,[],1),[],3);
            values(:,4)=liveLevel(chunk,bin);
            values(:,5)=liveLevel(heard,bin);
            if hasReference
                values(:,6)=liveLevel(target,bin);
            else
                values(:,6)=NaN;
            end
            [inputBounds,inputTerms]=liveWaveStats(chunk,bin);
            [outputBounds,outputTerms]=liveWaveStats(output,bin);
            values=[values inputBounds outputBounds inputTerms outputTerms];
            history=[history(size(values,1)+1:end,:); values];
            sourceIndex=mod(sourceIndex-1+block,sampleCount)+1;
            if finalBlock
                sourceIndex=sampleCount+1;
                break
            end
            untilRefresh=untilRefresh-block;
            if untilRefresh<=0
                redraw('Playing');
                untilRefresh=untilRefresh+fs/20;
                drawnow limitrate
            end
        end
    end
end

function liveWithWriter(fs,stream,finish)
% Keep cleanup guards outside the figure callback's shared workspace so the
% hardware is released on pause, window close, exception and interruption.
uiCleanup=onCleanup(finish); %#ok<NASGU>
writer=audioDeviceWriter(fs);
deviceCleanup=onCleanup(@() release(writer)); %#ok<NASGU>
stream(writer);
end

function [bounds,stereo]=liveWaveStats(samples,bin)
% Both channels contribute to the extrema. Summing to mono here would
% hide hard-panned peaks or make anti-phase stereo disappear.
left=reshape(samples(:,1),bin,[]);
right=reshape(samples(:,2),bin,[]);
bounds=[min(min(left,[],1),min(right,[],1));max(max(left,[],1),max(right,[],1))].';
stereo=[sum(left.^2,1);sum(right.^2,1);sum(left.*right,1)].';
end

function level=liveLevel(samples,bin)
power=reshape(mean(samples.^2,2),bin,[]);
level=10*log10(max(1e-12,mean(power,1))).';
end

function [x,fs,name]=liveReadSource(source,rate)
if isnumeric(source)
    x=double(source);
    fs=rate;
    name='Stereo input';
    if size(x,2)==1, name='Mono input (L = R)'; end
else
    [x,fs]=audioread(source);
    [~,name]=fileparts(char(source));
    if numel(name)>28, name=[name(1:25) '...']; end
end
assert(ismatrix(x) && isreal(x) && ~isempty(x) && size(x,2)<=2 && ...
       all(isfinite(x(:))),'Use nonempty, finite mono or stereo audio.');
if size(x,2)==1, x=[x x]; end
end

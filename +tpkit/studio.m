function studio(benchPlugin,startDemo)
connected=nargin>0 && ~isempty(benchPlugin);
% Capture and model inspection stay entirely outside the audio callback.
paper=[.065 .088 .098]; field=[.095 .125 .14]; muted=[.68 .75 .77];
white=[.95 .97 .95]; accent=[.32 .91 .76]; amber=[1 .68 .32]; blue=[.58 .78 1];
screen=get(0,'ScreenSize');
w=min(1024,max(864,screen(3)-72)); h=min(746,max(620,screen(4)-110));
scale=max(.89,min([1 w/1024 h/746]));
win=figure('Name','TracePress   /   Capture studio','NumberTitle','off', ...
    'MenuBar','none','ToolBar','none','WindowStyle','normal','Color',paper, ...
    'Units','pixels','Position',[max(8,(screen(3)-w)/2) max(40,(screen(4)-h)/2) w h], ...
    'Visible','off','Tag','TracePressStudio');
report=[]; example=false; testDry=[]; testRef=[]; busy=false;
caption('TracePress',[26 12 170 36],21,white,'left');
caption('CAPTURE    /    3',[205 21 208 24],11,accent,'left');
status=caption('Start with Capture example',[422 21 528 24],12,accent,'right');
sample=control('Capture example',[28 62 180 36],@(~,~) runCapture(true));
set(sample,'BackgroundColor',accent,'ForegroundColor',paper);
control('Save dry probe',[216 62 165 36],@writeProbe);
control('Capture wet WAV',[389 62 175 36],@(~,~) runCapture(false));
control('Load preset',[572 62 162 36],@loadPreset);
control('Play factory preset',[742 62 210 36],@(~,~) audition(0));
host=[]; hostIndices=[];
loadButton=control('Load plugin',[28 107 130 34],@loadEffect);
set(loadButton,'TooltipString','Choose a folder, then select a trusted stereo VST3 or macOS AU component.');
hostTitle=caption('No reference',[168 113 164 24],10,blue,'left');
hostMenu=uicontrol(win,'Style','popupmenu','Units','normalized','Position',bounds([338 108 166 32]), ...
    'String',{'Parameter'},'Value',1,'Enable','off','Callback',@showParameter, ...
    'FontSize',10*scale,'Interruptible','off','BusyAction','cancel','Tag','HostParameter');
hostSlider=uicontrol(win,'Style','slider','Units','normalized','Position',bounds([516 114 159 21]), ...
    'SliderStep',[.001 .025],'Enable','off','Callback',@editParameter, ...
    'Interruptible','off','BusyAction','cancel','Tag','HostSlider');
hostValue=caption('--',[681 113 119 24],10,white,'center');
learn=control('Learn plugin',[806 107 146 34],@learnEffect);
set(learn,'Enable','off','TooltipString','Measure the current settings silently at 48 kHz.');
title1=caption('DRY PROBE    /    dBFS',[28 121 365 25],10,muted,'left');
key1=caption('Left',[396 120 166 25],10,blue,'right');
key2=caption('Right',[567 120 182 25],10,amber,'right');
key3=caption('10.741 seconds',[752 120 200 25],10,accent,'right');
ax=scope([68 151 877 170],[-42 2]);
[x,fs]=tpkit.DemoAudio.probe();
sampled=(1:48:size(x,1)).';
time=(sampled-1)/fs;
drawTrace(ax,time,20*log10(abs(x(sampled,1))),blue,2.8,'-');
drawTrace(ax,time,20*log10(abs(x(sampled,2))),amber,1.3,'--');
title2=caption('STEREO DIFFERENCE    /    L minus R, dB',[28 360 295 22],10,muted,'left');
summary=caption('Asymmetric hits test the channel link',[325 360 627 22],10,blue,'right');
res=scope([68 389 877 73],[-32 32]);
drawTrace(res,time,20*log10(abs(x(sampled,1)./x(sampled,2))),accent,1.3,'-');
line1=caption('Capture example fits a reference. Press Play in the monitor to hear the fit on new drums.', ...
    [28 491 925 26],12,white,'left');
line2=caption('Load plugin opens a stereo effect. Select a parameter, adjust its value and click Learn plugin.', ...
    [28 518 925 25],10,muted,'left');
line3=caption('Or save the dry probe, render through a compressor at 48 kHz and choose Capture wet WAV.', ...
    [28 543 925 25],10,muted,'left');
openAfter=uicontrol(win,'Style','checkbox','Tag','OpenAfterCapture', ...
    'Units','normalized','Position',bounds([28 566 468 28]), ...
    'String','Open monitor after capture','Value',double(~connected), ...
    'FontSize',11*scale,'FontWeight','bold','BackgroundColor',paper,'ForegroundColor',accent, ...
    'TooltipString','Open a paused, editable copy after a successful fit. Clear to inspect results in Studio first.');
benchText=caption('Logic settings shows the knob values for your AU.',[511 570 441 22],10,muted,'right');
if connected
    set(benchText,'TooltipString','Latest block, pre-trim. Dual mono shows the larger reduction.');
    tp21BenchMeter(benchPlugin,win,benchText);
end
play=control('Apply & hear',[28 601 148 39],@(~,~) audition(1));
set(play,'TooltipString','Open an editable copy with these settings. Press Play in Live monitor.');
music=control('Music WAV',[184 601 129 39],@musicSource);
set(music,'TooltipString','Select dry audio and an optional aligned reference, then open the live monitor.');
one=control('Single path',[321 601 130 39],@(~,~) audition(2));
bench=control('Audio Test Bench',[459 601 180 39],@testBench);
set(bench,'TooltipString','Open a new bench with these settings applied.');
logicButton=control('Logic settings',[647 601 157 39],@showLogicSettings);
saveButton=control('Save preset',[812 601 140 39],@savePreset);
set(logicButton,'TooltipString','Show a settings sheet for the capture, or try the drum starting point.');
set([play music one bench saveButton],'Enable','off');
if connected
    set(line1,'String','Capture example fits a reference. Pause the bench before using Apply & hear.');
    set(logicButton,'TooltipString','Show the current bench settings. After capture, show the fit.');
end
set(win,'Visible','on');
if nargin>1 && startDemo
    runCapture(true);
end

    function pos=bounds(rect)
        if rect(2)>=120, rect(2)=rect(2)+46; end
        pos=[rect(1)/980 1-(rect(2)+rect(4))/712 rect(3)/980 rect(4)/712];
    end
    function obj=caption(str,rect,sz,c,align)
        obj=uicontrol(win,'Style','text','Units','normalized','Position',bounds(rect), ...
            'String',str,'HorizontalAlignment',align,'FontWeight','bold', ...
            'FontSize',(sz+double(sz<=10))*scale,'ForegroundColor',c,'BackgroundColor',paper);
    end
    function obj=control(str,rect,cb)
        obj=uicontrol(win,'Style','pushbutton','Units','normalized','Position',bounds(rect), ...
            'String',str,'FontSize',11*scale,'FontWeight','bold','Callback',cb, ...
            'Interruptible','off','BusyAction','cancel','ForegroundColor',white,'BackgroundColor',field);
    end
    function axisHandle=scope(rect,limits)
        axisHandle=axes('Parent',win,'Units','normalized','Position',bounds(rect), ...
            'Color',field,'XColor',muted,'YColor',muted,'XLim',[0 10.741], ...
            'XTick',0:2:10,'XTickLabel',{'0 s','2','4','6','8','10 s'}, ...
            'YLim',limits,'XGrid','on','YGrid','on','GridAlpha',.14,'TickLength',[0 0],'FontSize',10*scale);
    end
    function drawTrace(parent,t,v,c,lw,style)
        line('Parent',parent,'XData',t,'YData',v,'Color',c,'LineWidth',lw,'LineStyle',style);
    end
    function message(str,c)
        if isgraphics(win), set(status,'String',str,'ForegroundColor',c); end
    end
    function failure(problem)
        if ~isgraphics(win), return; end
        message('Check the input and retry',amber);
        errordlg(problem.message,'TracePress');
    end
    function loadEffect(~,~)
        if busy, return; end
        try
            selected=tpChooseEffect();
            if isempty(selected) || ~isgraphics(win), return; end
            message('Opening reference...',amber); drawnow;
            if ~isgraphics(win), return; end
            [candidate,name,items,indices]=tpOpenEffect(selected);
            if ~isgraphics(win), return; end
            host=candidate; hostIndices=indices;
            set(hostTitle,'String',name(1:min(end,19)),'TooltipString',selected);
            if isempty(indices)
                set(hostMenu,'Value',1,'String',{'Fixed settings'},'Enable','off');
                set(hostSlider,'Enable','off');
                set(hostValue,'String','--');
            else
                set(hostMenu,'Value',1,'String',items,'Enable','on');
                set(hostSlider,'Enable','on');
                showParameter([],[]);
            end
            set(learn,'Enable','on','BackgroundColor',accent,'ForegroundColor',paper);
            message('Adjust the reference, then click Learn plugin',accent);
        catch exception
            failure(exception);
        end
    end
    function showParameter(~,~)
        if busy || isempty(hostIndices), return; end
        try
            idx=hostIndices(get(hostMenu,'Value'));
            [value,meta]=getParameter(host,idx);
            set(hostSlider,'Value',min(1,max(0,double(value))));
            str=strtrim([char(meta.DisplayValue) ' ' char(meta.Label)]);
            if isempty(str), str=sprintf('%.1f %%',100*value); end
            set(hostValue,'String',str,'TooltipString',str);
        catch exception
            failure(exception);
        end
    end
    function editParameter(~,~)
        if busy || isempty(hostIndices), return; end
        try
            idx=hostIndices(get(hostMenu,'Value'));
            setParameter(host,idx,get(hostSlider,'Value'));
            message('Click Learn plugin to update the fit',accent);
        catch exception
            failure(exception);
        end
        showParameter([],[]);
    end
    function learnEffect(~,~)
        if busy || isempty(host), return; end
        busy=true;
        message('Rendering the probe and fitting dynamics...',amber);
        set(win,'Pointer','watch'); drawnow;
        if ~isgraphics(win), return; end
        try
            wet=tpHostRender(host,x,fs);
            [~,result]=tpkit.capture(x,wet,fs);
            delay=result.DelaySamples;
            assert(delay>=0 && delay<=round(.25*fs),'Unexpected latency. Try Capture wet WAV.');
            % Compare on different audio. Never audition the probe itself.
            [clip,rate]=tpkit.DemoAudio.groove();
            rendered=tpHostRender(host,clip,rate);
            if ~isgraphics(win), return; end
            report=result; example=false;
            testDry=clip; testRef=rendered(delay+(1:size(clip,1)),:);
            displayFit();
        catch exception
            failure(exception);
        end
        if isgraphics(win), set(win,'Pointer','arrow'); end
        busy=false;
    end
    function writeProbe(~,~)
        [name,path]=uiputfile('*.wav','Save stereo calibration signal','TracePress_dry.wav');
        if isequal(name,0), return; end
        try
            TracePress.makeProbe(fullfile(path,name));
            message('Probe saved    /    48 kHz, 24 bit',accent);
        catch exception
            failure(exception);
        end
    end
    function runCapture(isExample)
        if busy, return; end
        if ~isExample
            [name,path]=uigetfile('*.wav','Select the processed TracePress probe');
            if isequal(name,0), return; end
        end
        busy=true;
        message('Fitting response and checking stereo link...',amber);
        set(win,'Pointer','watch'); drawnow;
        if ~isgraphics(win), return; end
        try
            if isExample
                [~,result]=TracePress.example();
            else
                [~,result]=TracePress.capture(fullfile(path,name));
            end
            if ~isgraphics(win), return; end
            report=result; example=isExample; testDry=[]; testRef=[];
            displayFit();
        catch exception
            failure(exception);
        end
        if isgraphics(win), set(win,'Pointer','arrow'); end
        busy=false;
    end
    function loadPreset(~,~)
        [file,folder]=uigetfile('*.json','Open TracePress preset');
        if isequal(file,0), return; end
        try
            preset=tpkit.Preset.settings(tpkit.Preset.read(fullfile(folder,file)));
            % A preset has no associated measurement or single-path model.
            % Discard any previous capture, including its reference track.
            report=struct('Settings',preset,'OnePath',[]);
            example=false; testDry=[]; testRef=[];
            delete(get(ax,'Children')); delete(get(res,'Children'));
            set(ax,'XLim',[0 10.741],'YLim',[-42 2]);
            set(res,'XLim',[0 10.741],'YLim',[-32 32]);
            set(title1,'String','DRY PROBE    /    dBFS');
            set(key1,'String','Left'); set(key2,'String','Right');
            set(key3,'String','10.741 seconds');
            drawTrace(ax,time,20*log10(abs(x(sampled,1))),blue,2.8,'-');
            drawTrace(ax,time,20*log10(abs(x(sampled,2))),amber,1.3,'--');
            set(title2,'String','STEREO DIFFERENCE    /    dB');
            drawTrace(res,time,20*log10(abs(x(sampled,1)./x(sampled,2))),accent,1.3,'-');
            set(summary,'String','Calibration signal only    /    No measurement stored');
            set(summary,'TooltipString','Use Music WAV to add an aligned reference.');
            displaySettings(preset,true);
            message('Preset loaded    /    Apply & hear',accent);
        catch exception
            failure(exception);
        end
    end
    function musicSource(~,~)
        [file,folder]=uigetfile('*.wav','Choose unprocessed music');
        if isequal(file,0), return; end
        source=fullfile(folder,file);
        [file,folder]=uigetfile('*.wav','Optional aligned reference WAV (Cancel for dry only)');
        reference=[];
        if ~isequal(file,0), reference=fullfile(folder,file); end
        % Only commit a new pair after rate, duration and audio checks.
        try
            openLive(1,source,reference);
            testDry=source; testRef=reference;
            if isempty(reference)
                message('Music WAV    /    No reference selected',accent);
            else
                message('Music WAV    /    Check alignment by ear',accent);
            end
        catch exception
            failure(exception);
        end
    end
    function displayFit()
        data=report.Probe;
        s=report.Settings;
        set(title1,'String','OUTPUT GAIN    /    dB');
        set(summary,'TooltipString','Dotted lines separate training, validation and stereo tests.');
        set(key1,'String','Measured'); set(key2,'String','Single path');
        set(key3,'String','Selected fit');
        delete(get(ax,'Children')); delete(get(res,'Children'));
        values=[data.Measured;data.Fitted;data.Single];
        limits=[floor(min([values;0]))-1 ceil(max([values;0]))+1];
        set(ax,'XLim',[0 data.Time(end)],'YLim',limits);
        drawTrace(ax,data.Time,data.Single,amber,1.35,'-');
        drawTrace(ax,data.Time,data.Measured,blue,3.1,'-');
        drawTrace(ax,data.Time,data.Fitted,accent,1.5,'--');
        set(title2,'String','FIT ERROR    /    dB');
        first=data.Single-data.Measured;
        final=data.Fitted-data.Measured;
        span=max(.01,1.1*max(abs([first;final])));
        set(res,'XLim',[0 data.Time(end)],'YLim',[-span span]);
        drawTrace(res,data.Time,first,amber,1.1,'-');
        drawTrace(res,data.Time,final,accent,1.7,'-');
        for edge=[data.ValidationStart data.StereoStart]
            if edge<data.Time(end)
                drawTrace(ax,[edge edge],limits,muted,1,':');
                drawTrace(res,[edge edge],[-span span],muted,1,':');
            end
        end
        set(summary,'String',sprintf('Validation RMSE     Single %.3g     Fit %.3g dB', ...
            report.SingleValidationRMSE_dB,report.ValidationRMSE_dB));
        displaySettings(s,false);
        launch=get(openAfter,'Value');
        if launch && ~prepareAudition(1), return; end
        if report.ValidationRMSE_dB>.5
            message('Approximate fit    /    check by ear',amber);
        elseif launch
            message('Capture ready    /    press Play in the monitor',accent);
        else
            message('Capture ready    /    click Apply & hear',accent);
        end
    end
    function displaySettings(s,fromPreset)
        detector='Peak'; if s.RMS, detector='RMS'; end
        topology='feedforward'; if s.Feedback, topology='feedback'; end
        link='max link'; if s.MeanLink, link='mean link'; end
        if s.Independent, link='dual mono'; end
        if fromPreset
            set(line1,'String',sprintf('Preset    /    %s    /    %s    /    %s    /    Space %+.1f %%    Anchor %.0f Hz', ...
                detector,topology,link,s.Space,s.Anchor));
        else
            if ~report.LinkIdentified, link='max link (uncertain)'; end
            set(line1,'String',sprintf('%s    /    %s    /    %s    /    %s    /    offset %+d samples', ...
                report.Selected,detector,topology,link,report.DelaySamples));
        end
        set(line2,'String',sprintf('Threshold  %.2f dB       Ratio  %.2f : 1       Knee  %.2f dB       Trim  %+.2f dB', ...
            s.Threshold,s.Ratio,s.Knee,s.Trim));
        timings=sprintf('A  %.2f / %.2f ms',s.Attack,s.Release);
        if s.Memory>0
            timings=[timings sprintf('       B  %.2f / %.2f ms       B mix  %.1f %%', ...
                s.BodyAttack,s.BodyRelease,s.Memory)];
            if fromPreset
                set(one,'Enable','off');
            else
                set(one,'Enable','on');
            end
        else
            timings=[timings '       B bypassed'];
            set(one,'Enable','off');
        end
        set(line3,'String',['Attack / release       ' timings]);
        set(logicButton,'TooltipString','Show these settings for manual entry in Logic.');
        set([play music bench saveButton],'Enable','on');
        set(play,'BackgroundColor',accent,'ForegroundColor',paper);
        set(sample,'BackgroundColor',field,'ForegroundColor',white);
        if ~connected, set(benchText,'String','Logic settings shows the current parameters.'); end

    end
    function audition(whichModel)
        if busy, return; end
        busy=true;
        prepareAudition(whichModel);
        busy=false;
    end
    function opened=prepareAudition(whichModel)
        opened=false;
        try
            if whichModel==0
                tpkit.live(TracePress,[],[]);
                opened=true;
                return
            end
            if isempty(testDry)
                [clip,rate]=tpkit.DemoAudio.groove();
                if example
                    testRef=tpkit.DemoAudio.exampleReference(clip,rate);
                end
                testDry=clip;
            end
            if ~isgraphics(win), return; end
            openLive(whichModel,testDry,testRef);
            opened=true;
        catch exception
            if ~isgraphics(win), return; end
            message('Monitor unavailable    /    retry when ready',amber);
            errordlg(exception.message,'TracePress monitor');
        end
    end
    function openLive(whichModel,dryInput,aligned)
        settings=report.Settings;
        baseline=[];
        if whichModel==2
            settings=report.OnePath;
        elseif ~isempty(aligned) && settings.Memory>0
            baseline=report.OnePath;
        end
        tpkit.live(tpkit.Preset.apply(settings),dryInput,aligned,baseline);
    end
    function showLogicSettings(~,~)
        if ~isempty(report)
            tpkit.logicSheet(tpkit.Preset.apply(report.Settings));
        elseif connected
            tpkit.logicSheet(benchPlugin);
        else
            TracePress.logic();
        end
    end
    function testBench(~,~)
        try
            audioTestBench(tpkit.Preset.apply(report.Settings));
        catch exception
            failure(exception);
        end
    end
    function savePreset(~,~)
        [name,path]=uiputfile('*.json','Save captured settings','TracePress_preset.json');
        if isequal(name,0), return; end
        try
            tpkit.Preset.write(fullfile(path,name),tpkit.Preset.settings(tpkit.Preset.apply(report.Settings)));
            message('Saved    /    recall with Load preset',accent);
        catch exception
            failure(exception);
        end
    end
end


function tp21BenchMeter(p,win,h)
% Sample the last completed host block. This is a read-only snapshot, not
% a peak measurement. The Live monitor separately measures peaks on audio.
if exist('timer','class')~=8 && exist('timer','file')~=2
    tp21ReadBench(p,h);
    return
end
refreshTimer=timer('ExecutionMode','fixedSpacing','Period',.1,'BusyMode','drop', ...
    'Name','TracePress bench readout','TimerFcn',@(~,~) tp21ReadBench(p,h));
set(win,'DeleteFcn',@(~,~) tp21StopClock(refreshTimer));
start(refreshTimer);
end

function tp21ReadBench(p,h)
if ~isgraphics(h), return; end
try
    db=p.currentReduction();
    str=sprintf('Bench GR    /    A %.1f    B %.1f    Mix %.1f dB',db(1),db(2),db(3));
catch
    str='Bench disconnected';
end
if isgraphics(h) && ~strcmp(get(h,'String'),str), set(h,'String',str); end
end

function tp21StopClock(refreshTimer)
if isvalid(refreshTimer)
    stop(refreshTimer);
    delete(refreshTimer);
end
end

function path=tpChooseEffect()
% Choose the parent folder first. macOS packages need not be selectable
% as ordinary files. Inspect filenames only and load one explicit choice.
path='';
start=pwd;
if ismac && isfolder('/Library/Audio/Plug-Ins'), start='/Library/Audio/Plug-Ins'; end
base=uigetdir(start,'Choose the folder containing the reference plugin');
if isequal(base,0), return; end
suffix={'.vst3'};
if ismac, suffix{end+1}='.component'; end
[~,~,ext]=fileparts(base);
if any(strcmpi(ext,suffix)), path=base; return; end
listing=dir(base);
names={};
for k=1:numel(listing)
    [~,~,ext]=fileparts(listing(k).name);
    if any(strcmpi(ext,suffix)) && ~startsWith(listing(k).name,'.')
        names{end+1}=listing(k).name; %#ok<AGROW>
    end
end
assert(~isempty(names),'Choose the immediate parent folder of a VST3 or macOS AU component.');
[idx,ok]=listdlg('ListString',names,'SelectionMode','single','ListSize',[420 300], ...
    'Name','Reference effect','PromptString','Select a trusted stereo effect to load in MATLAB.');
if ok, path=fullfile(base,names{idx}); end
end

function [host,name,labels,indices]=tpOpenEffect(path)
host=loadAudioPlugin(path);
assert(isa(host,'externalAudioPlugin'),'Choose a stereo effect.');
details=info(host);
assert(details.InputChannels==2 && details.OutputChannels==2, ...
    'Choose a stereo effect with two inputs and two outputs. Use Capture wet WAV for other layouts.');
setSampleRate(host,48000);
host.DisplayMode='Parameters';
name=char(details.PluginName);
labels={}; indices=[];
for j=1:double(details.NumParams)
    try
        [value,meta]=getParameter(host,j);
        if ~isscalar(value) || ~isfinite(value) || value<0 || value>1, continue; end
        labels{end+1}=sprintf('%d   %s',j,char(meta.DisplayName)); %#ok<AGROW>
        indices(end+1)=j; %#ok<AGROW>
    catch
        % Some third-party parameters cannot be queried independently.
    end
end
end

function wet=tpHostRender(host,dry,fs)
% Feed silence before each take to let old detector states decay. Flush
% a quarter second after the signal to cover the probe alignment range.
block=512;
lead=ceil(fs/block)*block;
count=size(dry,1);
frames=ceil((lead+count+round(.25*fs))/block)*block;
in=zeros(frames,2);
in(lead+(1:count),:)=dry;
wet=zeros(frames,2);
for first=1:block:frames
    rows=first:first+block-1;
    frame=process(host,in(rows,:));
    assert(isnumeric(frame) && isreal(frame) && isequal(size(frame),[block 2]) && ...
        all(isfinite(frame(:))) && max(abs(frame(:)))<32, ...
        'Invalid stereo output from reference. Check plugin settings.');
    wet(rows,:)=double(frame);
end
wet=wet(lead+1:end,:);
assert(max(abs(wet(:)))>1e-7,'The reference produced silence. Check activation and routing.');
end

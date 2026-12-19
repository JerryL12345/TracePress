function ui = stereoInterface(query)
% MATLAB initializes the interface once at class load. This code is never
% called by process, reset or inspect. Use a unique local folder so two
% students running builds on the same machine cannot share stale artwork.
persistent status
if nargin>0
    assert(strcmp(query,'status'),'Unsupported panel query.');
    ui=status;
    return
end
status=struct('Version','3.1.0','SkinActive',false,'DialsActive',false, ...
    'Message','Plain controls requested.');
if ~strcmp(getenv('TRACEPRESS_BASIC_UI'),'1')
    try
        folder=tempname;
        [ok,reason]=mkdir(folder);
        assert(ok,'Cannot create the panel folder. %s',reason);
        panel=fullfile(folder,'TracePressPanel.png');
        tp21WritePanel(panel);
        try
            strip=fullfile(folder,'TracePressDial.png');
            tp21Dial(strip);
            ui=tp21Controls(panel,strip);
            status.DialsActive=true;
            status.Message='Panel ready. Custom knob frames are for exported plugins.';
        catch dialProblem
            ui=tp21Controls(panel,'');
            status.Message=['Panel ready with standard knobs. ' dialProblem.message];
        end
        status.SkinActive=true;
        return
    catch panelProblem
        status.Message=['Using labelled standard controls. ' panelProblem.message];
    end
end
ui=tp21Controls('','');
end

function ui=tp21Controls(panel,strip)
% The first fourteen controls retain their v2 order, names and ranges.
% Grid padding order is left, bottom, right, top. The panel and the grid
% have the same 772 x 586 extent. The unused rows separate native controls.
if ~isempty(panel)
    layout={[1 1;4 2],[1 4;4 4],[1 6;4 7],[1 9;4 10], ...
            [8 1;11 2],[8 4;11 4],[8 6;11 7],[8 9;11 10], ...
            [2 12],[4 12;5 12],[10 12],[13 12],[13 2;14 10],[7 12;8 12], ...
            [16 2;16 6],[16 10;16 12]};
    grid=audioPluginGridLayout('RowHeight',[14 34 41 21 13 41 10 24 41 34 11 30 34 8 22 42], ...
        'ColumnWidth',[80 40 12 120 20 64 56 12 48 72 44 140], ...
        'RowSpacing',0,'ColumnSpacing',0,'Padding',[32 62 32 104]);
    label='none';
    background={'BackgroundColor',[16 23 27]/255,'BackgroundImage',panel};
else
    % A read-only temporary directory must never leave controls unlabelled.
    layout={[2 1],[2 2],[2 3],[2 4],[4 1],[4 2],[4 3],[4 4], ...
            [6 1],[6 2],[6 3],[6 4],[8 1;8 3],[8 4],[10 1;10 2],[10 3;10 4]};
    grid=audioPluginGridLayout('RowHeight',[22 100 22 100 22 34 22 38 22 38], ...
        'ColumnWidth',[142 142 142 142],'RowSpacing',6,'ColumnSpacing',14, ...
        'Padding',[20 18 20 18]);
    label='above';
    background={'BackgroundColor',[.84 .91 .90]};
end
knob={'Style','rotaryknob','EditBoxLocation','below','DisplayNameLocation',label};
if ~isempty(strip)
    knob=[knob {'Filmstrip',strip,'FilmstripFrameSize',[84 84]}];
end
menu={'Style','dropdown','DisplayNameLocation',label};
ui=audioPluginInterface( ...
    audioPluginParameter('Threshold','Mapping',{'lin',-48,0},'Label','dB','Layout',layout{1},knob{:}), ...
    audioPluginParameter('Ratio','Mapping',{'log',1,20},'Layout',layout{2},knob{:}), ...
    audioPluginParameter('Knee','Mapping',{'lin',0,18},'Label','dB','Layout',layout{3},knob{:}), ...
    audioPluginParameter('Trim','DisplayName','Output trim','Mapping',{'lin',-12,12}, ...
        'Label','dB','Layout',layout{4},knob{:}), ...
    audioPluginParameter('Attack','DisplayName','A attack','Mapping',{'log',.2,150}, ...
        'Label','ms','Layout',layout{5},knob{:}), ...
    audioPluginParameter('Release','DisplayName','A release','Mapping',{'log',5,1000}, ...
        'Label','ms','Layout',layout{6},knob{:}), ...
    audioPluginParameter('BodyAttack','DisplayName','B attack','Mapping',{'log',.2,300}, ...
        'Label','ms','Layout',layout{7},knob{:}), ...
    audioPluginParameter('BodyRelease','DisplayName','B release','Mapping',{'log',5,2000}, ...
        'Label','ms','Layout',layout{8},knob{:}), ...
    audioPluginParameter('RMS','DisplayName','Detector','Mapping',{'enum','Peak','RMS'}, ...
        'Layout',layout{9},menu{:}), ...
    audioPluginParameter('Feedback','DisplayName','Circuit','Mapping',{'enum','Feedforward','Feedback'}, ...
        'Layout',layout{10},menu{:}), ...
    audioPluginParameter('MeanLink','DisplayName','Linked by','Mapping',{'enum','Maximum','Mean'}, ...
        'Layout',layout{11},menu{:}), ...
    audioPluginParameter('Delta','DisplayName','Listen','Mapping',{'enum','Output','Removed'}, ...
        'Layout',layout{12},menu{:}), ...
    audioPluginParameter('Memory','DisplayName','B mix','Mapping',{'lin',0,100}, ...
        'Label','%','Style','hslider','EditBoxLocation','right', ...
        'Layout',layout{13},'DisplayNameLocation',label), ...
    audioPluginParameter('Independent','DisplayName','Channels','Mapping',{'enum','Linked','Dual mono'}, ...
        'Layout',layout{14},menu{:}), ...
    audioPluginParameter('Space','Mapping',{'lin',-100,100}, ...
        'Label','%','Style','hslider','EditBoxLocation','right', ...
        'Layout',layout{15},'DisplayNameLocation',label), ...
    audioPluginParameter('Anchor','Mapping',{'log',60,320}, ...
        'Label','Hz','Style','hslider','EditBoxLocation','right', ...
        'Layout',layout{16},'DisplayNameLocation',label), ...
    grid,'PluginName','TracePress','UniqueId','TpM3','VendorVersion','3.1.0', ...
    'InputChannels',2,'OutputChannels',2,background{:});
end

function tp21WritePanel(file)
asset=fullfile(fileparts(mfilename('fullpath')),'TracePressPanel.b64');
bytes=matlab.net.base64decode(regexprep(fileread(asset),'\s',''));
[fid,reason]=fopen(file,'wb');
assert(fid>=0,'Cannot write the panel. %s',reason);
cleanup=onCleanup(@() fclose(fid)); %#ok<NASGU>
assert(fwrite(fid,bytes,'uint8')==numel(bytes),'Incomplete panel write.');
end

function tp21Dial(file)
% Draw the DAW dial strip from signed distances. The full range is 270
% degrees. Each frame adds a live value arc and a white index on the dial.
n=84; frames=101;
[x,y]=meshgrid((1:n)-(n+1)/2);
r=hypot(x,y);
angle=atan2(x,-y);
span=.75*pi;
sweep=tp21Cover((span-abs(angle))*33);
ring=tp21Cover(1.65-abs(r-33)).*sweep;
tick=tp21Cover(.68-abs(sin(angle*8))*4.7).*tp21Cover(1.25-abs(r-39)).*sweep;
face=tp21Cover(28-r);
opacity=max(face,max(ring,tick));
base=ones(n,n,3).*reshape([81 102 110],1,1,3);
base=tp21Paint(base,tp21Cover(30-r),[8 14 17]);
base=tp21Paint(base,tp21Cover(27-r),[90 109 114]);
base=tp21Paint(base,tp21Cover(26-r),[26 34 39]);
shade=tp21Cover(24-r);
light=(24-y)*.48+(24-x)*.12;
base=base.*(1-shade)+(reshape([31 43 48],1,1,3)+light).*shade;
pixels=zeros(n*frames,n,3,'uint8');
for k=1:frames
    a=span*(2*(k-1)/(frames-1)-1);
    arc=tp21Cover((a-angle)*33).*tp21Cover(2-abs(r-33)).*sweep;
    dial=tp21Paint(base,arc,[80 237 197]);
    along=x*sin(a)-y*cos(a);
    cross=x*cos(a)+y*sin(a);
    pointer=tp21Cover(1.6-hypot(cross,along-min(22,max(12,along))));
    dial=tp21Paint(dial,pointer,[242 254 251]);
    pixels((k-1)*n+(1:n),:,:)=uint8(dial);
end
imwrite(pixels,file,'Alpha',repmat(uint8(255*opacity),frames,1));
end

function c=tp21Cover(d)
c=min(1,max(0,d+.5));
end

function rgb=tp21Paint(rgb,mask,color)
rgb=rgb.*(1-mask)+mask.*reshape(color,1,1,3);
end

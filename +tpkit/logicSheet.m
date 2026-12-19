function logicSheet(p)
% Provide a readable transfer sheet, without changing an installed AU,
% saving files or changing a Logic session.
bg=[.065 .088 .098]; field=[.105 .145 .16]; white=[.95 .97 .95];
mint=[.32 .91 .76]; muted=[.72 .79 .82]; amber=[1 .72 .40]; purple=[.76 .68 1];
sy=get(0,'ScreenSize');
w=min(790,max(700,sy(3)-80)); h=min(512,max(440,sy(4)-100));
f=figure('Name','TracePress   /   Logic settings','NumberTitle','off', ...
    'MenuBar','none','ToolBar','none','WindowStyle','normal','Color',bg, ...
    'Units','pixels','Position',[max(8,(sy(3)-w)/2) max(30,(sy(4)-h)/2) w h], ...
    'Visible','off','Tag','TracePressLogic');
row('TracePress',[24 16 251 34],20,white,bg,'left');
row('LOGIC PRO    /    AU SETTINGS',[304 23 460 27],12,mint,bg,'right');
row('Set these values in Logic, then save a setting in the plug-in menu.', ...
    [25 62 740 26],12,muted,bg,'left');
mode={'Peak','RMS'}; circuit={'Feedforward','Feedback'};
channels={'Linked','Dual mono'}; link={'Maximum','Mean'}; listen={'Output','Removed'};
keys={'Threshold','Ratio','Knee','Output trim','A attack','A release','B attack','B release', ...
      'Detector','Circuit','Channels','Link mode','B mix','Listen','Space','Anchor'};
vals={number(p.Threshold,' dB'),number(p.Ratio,''),number(p.Knee,' dB'),number(p.Trim,' dB'), ...
      number(p.Attack,' ms'),number(p.Release,' ms'),number(p.BodyAttack,' ms'), ...
      number(p.BodyRelease,' ms'),mode{1+double(p.RMS)},circuit{1+double(p.Feedback)}, ...
      channels{1+double(p.Independent)},link{1+double(p.MeanLink)}, ...
      number(p.Memory,' %'),listen{1+double(p.Delta)},number(p.Space,' %'),number(p.Anchor,' Hz')};
if p.Independent, vals{12}='Ignored'; end
for j=1:16
    left=24+188*mod(j-1,4);
    top=102+80*floor((j-1)/4);
    tint=white;
    if j>=5 && j<=6, tint=amber; end
    if j==7 || j==8, tint=purple; end
    if j>=13, tint=mint; end
    row(keys{j},[left top 176 24],11,tint,bg,'left');
    row(vals{j},[left top+25 176 36],14,white,field,'center');
end
row('Listen to Removed to find loud hits. Return to Output before you bounce.', ...
    [25 427 740 25],12,mint,bg,'left');
row('Space favours stereo tails over panned hits. Raise Anchor to protect more bass.', ...
    [25 459 740 27],11,muted,bg,'left');
set(f,'Visible','on');
    function s=number(v,u)
        if abs(v)<.0005, v=0; end
        s=[sprintf('%.5g',v) u];
    end
    function row(str,box,sz,fg,back,align)
        uicontrol(f,'Style','text','Units','normalized', ...
            'Position',[box(1)/790 1-(box(2)+box(4))/512 box(3)/790 box(4)/512], ...
            'FontSize',sz*min(1,w/790),'FontWeight','bold','ForegroundColor',fg, ...
            'BackgroundColor',back,'String',str,'HorizontalAlignment',align);
    end
end

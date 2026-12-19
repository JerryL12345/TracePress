function h = softKnee(env,threshold,width)
excess = 20*log10(max(env,1e-15))-threshold;
if width<1e-7
    h = max(0,excess);
else
    bend = min(width,max(0,excess+width/2));
    h = max(0,excess-width/2)+bend.^2/(2*width);
end
end

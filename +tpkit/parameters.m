function k = parameters(p,meanLink,independent,space,anchor)
% Snapshot the host parameters once per block. Use doubles for switch ramps.
%#codegen
k.Threshold = p.Threshold;
k.Ratio = p.Ratio;
k.Attack = p.Attack;
k.Release = p.Release;
k.BodyAttack = p.BodyAttack;
k.BodyRelease = p.BodyRelease;
k.Memory = p.Memory;
k.Trim = p.Trim;
k.Knee = p.Knee;
k.Delta = double(p.Delta);
k.RMS = double(p.RMS);
k.Feedback = double(p.Feedback);
k.MeanLink = meanLink;
k.Independent = independent;
k.Space = space;
k.Anchor = anchor;

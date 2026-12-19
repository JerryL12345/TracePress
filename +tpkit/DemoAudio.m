classdef DemoAudio
    % Deterministic calibration, separate listening groove and synthetic target.
    methods (Static)
        function [dry,fs] = probe()
            fs = 48000;
            introDb = [-38 -28 -18 -12 -6 -2 -9 -17 -28 -36];
            introMs = [460 220 300 300 380 350 300 280 230 270];
            bursts = [4 15 40 125 480 850];
            levels = [introDb repmat([-3 -24 -11 -36],1,6) -8 -20 -5 -33 -3 -12 -22 -34];
            widths = [introMs reshape([bursts;repmat([240;100;160],1,6)],1,[]) ...
                      30 55 160 400 42 60 90 300];
            % A second, asymmetric stereo passage identifies average versus maximum link.
            left = [levels -5 -32 -23 -31 -7 -11 -28 -34];
            right = [levels -31 -32 -4 -31 -15 -6 -8 -34];
            frames = round([widths 240 175 280 215 230 190 345 325]*fs/1000);
            n = (0:sum(frames)-1).';
            phase = 2*pi*(0.012341*n+0.000000391729*n.^2);
            carrier = 2*double(sin(phase)>=0)-1;
            dry = [carrier.*repelem(10.^(left/20),frames).' ...
                   carrier.*repelem(10.^(right/20),frames).'];
        end

        function [x,fs] = groove()
            % Deterministic original drum and bass phrase. Keep the caller's RNG intact.
            fs = 48000;
            t = (0:round(.46*fs)-1).'/fs;
            x = zeros(8*fs,2);
            % A deterministic pseudo-noise burst for the snares and hats.
            nz = mod(sin((1:numel(t)).'*45.129)*12345.678,1)*2-1;
            hat = [0;diff(nz)].*exp(-t*54);
            snare = (.47*nz+.27*sin(2*pi*(186*t+1.3*(1-exp(-65*t))))).*exp(-t*15);
            kick = sin(2*pi*(49*t+3.4*(1-exp(-45*t)))).*exp(-t*13);
            notes = [43 43 46 41 39 43 48 46];
            for beat=0:15
                pos = .5*beat;
                pitch = 440*2^((notes(mod(beat,8)+1)-69)/12);
                bass = (.7*sin(2*pi*pitch*t)+.21*sin(4*pi*pitch*t)).*exp(-t*5).*(1-exp(-t*120));
                x = tpkit.DemoAudio.addHit(x,bass,pos+.038,fs,[.28 .27]);
                if mod(beat,2)==0
                    x = tpkit.DemoAudio.addHit(x,kick,pos,fs,[.78 .78]);
                else
                    x = tpkit.DemoAudio.addHit(x,snare,pos+.005,fs,[.84 .68]);
                end
                if mod(beat,4)==2
                    x = tpkit.DemoAudio.addHit(x,kick,pos+.31,fs,[.47 .47]);
                end
                x = tpkit.DemoAudio.addHit(x,hat,pos+.02,fs,[.058 .11]);
                x = tpkit.DemoAudio.addHit(x,hat,pos+.269,fs,[.10 .064]);
                if mod(beat,4)==3
                    x = tpkit.DemoAudio.addHit(x,snare,pos+.39,fs,[.13 .18]);
                end
            end
            x = .84*x/max(abs(x(:)));
            fade = round(fs*.015);
            x(end-fade+1:end,:) = x(end-fade+1:end,:).*linspace(1,0,fade).';
        end

        function x = addHit(x,hit,time,fs,balance)
            first = 1+round(time*fs);
            last = min(size(x,1),first+numel(hit)-1);
            x(first:last,:) = x(first:last,:)+hit(1:last-first+1)*balance;
        end

        function y = exampleReference(x,fs)
            % Independent synthetic test target. Its ratio and attack times are never
            % passed to the fitter. Keep a different knee width from the factory preset.
            level = max(abs(x),[],2);
            a = tpkit.DemoAudio.referenceLane(level,fs,3.8,46);
            b = tpkit.DemoAudio.referenceLane(level,fs,85,335);
            y = x.*(10^(1.5/20)*(.60*a+.40*b));
        end

        function gain = referenceLane(level,fs,attack,release)
            % For the example use contiguous constant runs to accelerate the long probe.
            starts = [1; find(diff(level)~=0)+1];
            env = zeros(size(level));
            state = 0;
            if numel(starts)<200
                edges = [starts;numel(level)+1];
                for k=1:numel(starts)
                    frames = (starts(k):edges(k+1)-1).';
                    v = level(starts(k));
                    time = release;
                    if v>state, time=attack; end
                    env(frames) = v+(state-v)*exp(-(1:numel(frames)).'*1000/(fs*time));
                    state = env(frames(end));
                end
            else
                a = exp(-1000/(fs*attack));
                b = exp(-1000/(fs*release));
                for k=1:numel(level)
                    pole = b;
                    if level(k)>state, pole=a; end
                    state = level(k)+pole*(state-level(k));
                    env(k) = state;
                end
            end
            gain = 10.^(-.8*tpkit.softKnee(env,-20,6.5)/20);
        end
    end
end

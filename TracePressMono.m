% TracePress Mono — Dual-path compression for single-channel tracks
classdef TracePressMono < audioPlugin
    % TRACEPRESSMONO  Native 1-in / 1-out edition of TracePress.
    %   audioTestBench(TracePressMono) starts fresh.
    %   [p,r] = TracePress.example(); m = p.asMono(); reuses a learned fit.
    %   B mix (Memory) blends A and B gain. No stereo stage is active.

    properties
        Threshold = -18
        Ratio = 4
        Attack = 6
        Release = 65
        BodyAttack = 60
        BodyRelease = 260
        Memory = 45
        Trim = 0
        Delta = false
        RMS = false
        Feedback = false
        Knee = 6
    end

    properties (Access=private)
        State = tpkit.initialState()
    end
    properties (Constant)
        PluginInterface = tpkit.monoInterface()
    end
    methods
        function reset(p)
            p.State = tpkit.initialState();
        end
        function y = process(p,x)
            [y,next] = tpkit.processBlock(x,getSampleRate(p),p.controls(),p.State,false);
            p.State = next;
        end
        function [y,gains] = inspect(p,x)
            % Advance the same stream once, also exposing pre-trim lane gains.
            [y,next,gains] = tpkit.processBlock(x,getSampleRate(p),p.controls(),p.State,true);
            p.State = next;
        end

    end
    methods (Access=private)
        function k = controls(p)
            k = tpkit.parameters(p,0,0,0,130);
        end
    end
end

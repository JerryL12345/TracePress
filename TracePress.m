% TracePress — An Adaptive Dual-Path Compressor with Reference Learning and Dynamics-Driven Stereo Imaging
classdef TracePress < audioPlugin
    % TRACEPRESS  Stereo drum compression with two editable gain envelopes.
    %   TracePress.demo() fits an example and opens a paused monitor.
    %   Press Play. Compare Single null to Fit null, then return to Output.
    %   TracePress.studio() learns a reference. TracePress.live() starts dry/processed listening.
    %   Memory is B mix (0 = all A, 100 = all B). Independent gives L/R
    %   separate detectors, so panned transients may move in the image.
    %   Use p.asMono() for a 1-in / 1-out instance with the same settings.
    %   Keep the +tpkit directory beside this class.
    %
    %   To check the fit without playback, run these commands in MATLAB.
    %      [p,r] = TracePress.example();
    %      disp(r.Selected)
    %      disp([r.SingleValidationRMSE_dB r.ValidationRMSE_dB])
    %   The synthetic target blends 40 percent of the slow path. The two
    %   numbers compare single and selected gain error on the validation
    %   phrase used for model selection. The listening groove is separate.
    %
    %   TracePress.feedbackTest() measures a synthetic soft-knee feedback
    %   target from this same processor family. It compares the single and
    %   selected models on two seconds of music excluded from fitting.
    %   These results describe that controlled test only.
    %   Space adjusts the high-passed Side signal after compression.
    %   The difference between the A and B gains modulates its depth.
    %   Widening follows the fraction of upper Side power not predicted by
    %   upper Mid. A second limit uses their short-term power balance.
    %   Negative Space narrows deliberately. The mono sum is preserved.
    %   TracePress.spaceTest() isolates these effects at a 1:1 ratio.
    %
    %   audioTestBench(TracePress) opens the real-time processor.
    %   TracePress.verify() runs source and host validation checks.
    %   Capture and the live plots run in MATLAB. Generated plugins expose
    %   the 16 real-time controls. The interface creates temporary artwork.
    %   For plain controls, call setenv('TRACEPRESS_BASIC_UI','1') before
    %   first loading the class in a new MATLAB session.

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
        MeanLink = false
        Independent = false
        Knee = 6
        Space = 0
        Anchor = 130
    end

    properties (Access=private)
        State = tpkit.initialState()
    end
    properties (Constant)
        PluginInterface = tpkit.stereoInterface()
    end
    methods
        function visualize(p)
            % Called by Audio Test Bench, independent of audio processing.
            tpkit.studio(p);
        end
        function db=currentReduction(p)
            % Latest block, before makeup. For dual mono use the greater
            % reduction per meter. Never advance or reset any host state.
            st=p.State;
            db=zeros(1,3);
            if st.initialized
                left=[st.gainA st.gainB];
                right=left+st.independent*([st.rightGainA st.rightGainB]-left);
                mixed=left(1)+st.blend*(left(2)-left(1));
                other=right(1)+st.blend*(right(2)-right(1));
                value=min([left mixed],[right other]);
                db=max(0,-20*log10(max(1e-12,value)));
            end
        end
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

        function m = asMono(p)
            % Copy the current settings. Start a fresh stream at the same rate.
            m = TracePressMono;
            for key = {'Threshold','Ratio','Attack','Release','BodyAttack','BodyRelease', ...
                       'Memory','Trim','Delta','RMS','Feedback','Knee'}
                m.(key{1}) = p.(key{1});
            end
            setSampleRate(m,getSampleRate(p));
            reset(m);
        end

    end
    methods (Access=private)
        function k = controls(p)
            k = tpkit.parameters(p,double(p.MeanLink),double(p.Independent),p.Space,p.Anchor);
        end
    end
    methods (Static)
        function demo()
            % One call to fit, apply and open a paused listening comparison.
            tpkit.studio([],true);
        end
        function info=panelInfo()
            info=tpkit.stereoInterface('status');
        end
        function p=smashKit()
            % Manual starting point for stereo drums. Tune the threshold
            % to the source and match output trim by ear at equal loudness.
            p=TracePress;
            p.Threshold=-22; p.Ratio=4; p.Knee=6; p.Trim=0;
            p.Attack=2; p.Release=60;
            p.BodyAttack=35; p.BodyRelease=220;
            p.Memory=40;
        end
        function logic(p)
            if nargin==0, p=TracePress.smashKit(); end
            tpkit.logicSheet(p);
        end
        function [x,fs] = makeProbe(file)
            [x,fs] = tpkit.DemoAudio.probe();
            if nargin > 0 && ~isempty(file)
                audiowrite(file,x,fs,'BitsPerSample',24);
            end
        end
        function [p,report] = capture(wetFile,dryFile)
            [wet,fs] = audioread(wetFile);
            assert(fs==48000 && size(wet,2)<=2 && all(isfinite(wet(:))), ...
                'Use a 48 kHz mono or stereo wet print of the TracePress probe.');
            if nargin < 2 || isempty(dryFile)
                dry = tpkit.DemoAudio.probe();
                % Accept the shorter, dual-mono first edition as well.
                if size(wet,1) < 9.3*fs
                    dry = dry(1:419568,:);
                end
            else
                [dry,dryRate] = audioread(dryFile);
                assert(dryRate==fs && size(dry,2)<=2 && all(isfinite(dry(:))), ...
                    'Use the original mono or stereo 48 kHz calibration signal.');
            end
            [p,report] = tpkit.capture(dry,wet,fs);
        end
        function [p,report] = example()
            [x,fs] = tpkit.DemoAudio.probe();
            [p,report] = tpkit.capture(x,tpkit.DemoAudio.exampleReference(x,fs),fs);
        end
        function [x,fs] = groove()
            [x,fs] = tpkit.DemoAudio.groove();
        end
        function studio()
            tpkit.studio();
        end
        function p = loadPreset(file)
            p=tpkit.Preset.read(file);
        end
        function live(plugin,audioFile,reference,onePath)
            if nargin<1, plugin=TracePress; end
            if nargin<2, audioFile=[]; end
            if nargin<3, reference=[]; end
            if nargin<4, onePath=[]; end
            tpkit.live(plugin,audioFile,reference,onePath);
        end
        function report = feedbackTest()
            % Additional offline test. No reference files needed.
            report = tpkit.feedbackTest();
        end
        function report = spaceTest()
            % Four controlled inputs, no audio device or external files.
            report = tpkit.spaceTest();
        end
        function report = verify(buildVST3)
            if nargin<1, buildVST3=false; end
            report = tpkit.verifyPlugins(buildVST3);
        end
    end
end

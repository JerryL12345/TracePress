classdef Preset
    % Offline parameter snapshots. Never serialize DSP state or the listening tap.
    methods (Static)
        function p = apply(s)
            p = TracePress;
            names = fieldnames(s);
            for j=1:numel(names)
                p.(names{j}) = s.(names{j});
            end
        end

        function write(file,settings)
            payload=jsonencode(settings);
            [fid,msg]=fopen(file,'w');
            assert(fid>=0,'Cannot open preset. %s',msg);
            cleanup=onCleanup(@() fclose(fid)); %#ok<NASGU>
            assert(fprintf(fid,'%s\n',payload)>0,'Cannot write preset.');
        end

        function keys=fields()
            keys={'Threshold','Ratio','Attack','Release','BodyAttack','BodyRelease', ...
                  'Memory','Trim','Knee','Space','Anchor','RMS','Feedback','MeanLink','Independent'};
        end

        function s = settings(plugin)
            % Save normal output parameters. Monitoring taps are audition-only.
            keys=tpkit.Preset.fields();
            s=struct();
            for n=1:numel(keys)
                s.(keys{n})=plugin.(keys{n});
            end
        end

        function p = read(file)
            s=jsondecode(fileread(file));
            assert(isstruct(s) && isscalar(s),'Invalid TracePress preset.');
            % Legacy presets have no spatial-stage parameters.
            if ~isfield(s,'Space'), s.Space=0; end
            if ~isfield(s,'Anchor'), s.Anchor=130; end
            keys=tpkit.Preset.fields();
            lo=[-48 1 .2 5 .2 5 0 -12 0 -100 60];
            hi=[0 20 150 1000 300 2000 100 12 18 100 320];
            assert(all(isfield(s,keys)),'Invalid TracePress preset.');
            p=TracePress;
            for j=1:numel(keys)
                value=s.(keys{j});
                if j<=numel(lo)
                    assert(isnumeric(value) && isreal(value) && isscalar(value) && ...
                        isfinite(value) && value>=lo(j) && value<=hi(j),'Invalid value for %s.',keys{j});
                else
                    assert(islogical(value) && isscalar(value),'Invalid switch for %s.',keys{j});
                end
                p.(keys{j})=value;
            end
        end
    end
end

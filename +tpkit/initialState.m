function state = initialState()
% Fixed-field stream memory, shared by the mono and stereo processors.
%#codegen

% Main detector and gain
state.envelopeA = 0;
state.envelopeB = 0;
state.gainA = 1;
state.gainB = 1;

% Smoothed parameters
state.threshold = 0;
state.strength = 0;
state.blend = 0;
state.trim = 0;
state.delta = 0;
state.feedback = 0;
state.meanLink = 0;
state.knee = 0;

% The first block starts at the requested settings
state.initialized = false;

% Right detector when Channels is Dual mono
state.rightEnvelopeA = 0;
state.rightEnvelopeB = 0;
state.rightGainA = 1;
state.rightGainB = 1;
state.independent = 0;

% Spatial filter memories and upper-band moments
state.space = 0;
state.cutoff = 0;
state.sideFilter = 0;
state.midPower = 0;
state.sidePower = 0;
state.sideDb = 0;
state.midFilter = 0;
state.crossPower = 0;

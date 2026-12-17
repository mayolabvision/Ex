function T = getRFflashes(trialParams, stimOnTime, frameTimes)
%GETRFFLASHES  One row per RF flash that was shown on an rfseq trial.
%
%   T = getRFflashes(trialParams, stimOnTime)
%   T = getRFflashes(trialParams, stimOnTime, frameTimes)
%
%   trialParams : struct holding the fields that ex_activeFixation_rfSeq
%                 sends with sendStruct each trial (rfX, rfY, rfRad,
%                 rfColorR/G/B, rfCnd, rfOnsetFrame, rfDurFrames,
%                 rfFrameRate, rfFramesShown, rfNumShown). Values may be
%                 numbers or the raw strings from the data file.
%   stimOnTime  : time of the STIM_ON code on this trial (any units/clock;
%                 output times use the same clock, in seconds if this is).
%   frameTimes  : optional. Times of each display frame of the sequence
%                 from the photodiode (frame 0 = first entry = the diode's
%                 white flash). If given, onsets/offsets come from these
%                 instead of the nominal frame rate.
%
%   T has columns: flash, cnd, x, y, rad, R, G, B, onsetFrame, durFrames,
%   onset, offset, complete (and pass, if logged). Only flashes that started are included;
%   'complete' is false for a flash cut off by a fixation break.
%   x/y are pixels from screen center, +y up (same as the XML).
%
%   Note: STIM_ON is sent right after showex confirms the first frame, so
%   nominal times can be offset by the network delay (~1 ms). Use the
%   photodiode frameTimes when you need frame-exact times.
%
% 2026/12/17 KK Noneman / Claude

if nargin < 3, frameTimes = []; end

g = @(name) asNum(trialParams.(name));
x = g('rfX'); y = g('rfY');
n = numel(x);
onF = g('rfOnsetFrame'); durF = g('rfDurFrames');
fr = g('rfFrameRate');

if isfield(trialParams,'rfFramesShown')
    framesShown = g('rfFramesShown');
else
    framesShown = onF(end) + durF(end); % assume it played fully
end

started = onF(:) < framesShown;
complete = onF(:) + durF(:) <= framesShown;

if isempty(frameTimes)
    onset  = stimOnTime + onF(:)/fr;
    offset = stimOnTime + min(onF(:)+durF(:), framesShown)/fr;
else
    frameTimes = frameTimes(:);
    ft = @(f) frameTimes(min(f, numel(frameTimes)-1) + 1);
    onset  = ft(onF(:));
    % offset = start of the first frame after the flash
    offF = min(onF(:)+durF(:), framesShown);
    offset = nan(n,1);
    ok = offF < numel(frameTimes);
    offset(ok) = frameTimes(offF(ok)+1);
    offset(~ok) = frameTimes(end) + 1/fr;
end

T = table((1:n)', g('rfCnd')', x(:), y(:), g('rfRad')', ...
    g('rfColorR')', g('rfColorG')', g('rfColorB')', onF(:), durF(:), ...
    onset, offset, complete, ...
    'VariableNames',{'flash','cnd','x','y','rad','R','G','B', ...
    'onsetFrame','durFrames','onset','offset','complete'});
if isfield(trialParams,'rfPass')
    T.pass = g('rfPass')'; % which pass through the grid each flash was in
end
T = T(started,:);
end

function v = asNum(v)
if ischar(v) || isstring(v)
    v = str2num(char(v)); %#ok<ST2NM> handles '1 2 3' vectors
end
v = double(v(:)');
end

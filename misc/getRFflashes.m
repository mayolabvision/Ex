function T = getRFflashes(trial, stimOnTime, frameTimes)
%GETRFFLASHES  One row per RF flash that was shown on an rfMapping_seq trial.
%
%   T = getRFflashes(trial, stimOnTime)
%   T = getRFflashes(trial, stimOnTime, frameTimes)
%
%   trial : struct for ONE trial with
%       x, y           dot positions of the trial's conditions, in the
%                      order runex sent them (same as you get them for
%                      rfMapping_dots: condition codes + xpos/ypos)
%       cnd            (optional) those condition numbers, same order
%       frameCount     frames each dot was on   (session parameter)
%       isiFrames      blank frames between dots (session parameter, default 0)
%       rfFramesShown  from the trial's end-of-trial struct
%       rfFrameRate    from the trial's end-of-trial struct
%       rfCnd          (only on trials with extra passes) display order
%   stimOnTime : time of the trial's STIM_ON code (output uses same clock)
%   frameTimes : optional photodiode time of each frame (frame 0 = the
%                diode's white flash); if given, used instead of the
%                nominal frame rate
%
%   With one pass per trial the dots were shown in runex's order, so flash
%   k is condition k. With extra passes, rfCnd gives the display order and
%   x/y are looked up by condition number (trial.cnd is then required).
%
%   T columns: flash, cnd, x, y, onsetFrame, onset, offset, complete.
%   Only flashes that started are included.
%
% 2026/12/17 KK Noneman / Claude

if nargin < 3, frameTimes = []; end
num = @(v) asNum(v);

x = num(trial.x); y = num(trial.y);
if isfield(trial,'cnd'), cnd = num(trial.cnd); else, cnd = 1:numel(x); end

if isfield(trial,'rfCnd') && ~isempty(trial.rfCnd)  % extra passes: reorder
    dispCnd = num(trial.rfCnd);
    [~, idx] = ismember(dispCnd, cnd);
    assert(all(idx > 0), 'getRFflashes: rfCnd has conditions not in trial.cnd');
    x = x(idx); y = y(idx); cnd = dispCnd;
end

n = numel(x);
fc = num(trial.frameCount);
isi = 0; if isfield(trial,'isiFrames'), isi = num(trial.isiFrames); end
fr = num(trial.rfFrameRate);
framesShown = num(trial.rfFramesShown);

onF = (0:n-1)' * (fc + isi);
offF = min(onF + fc, framesShown);
started = onF < framesShown;
complete = onF + fc <= framesShown;

if isempty(frameTimes)
    onset = stimOnTime + onF/fr;
    offset = stimOnTime + offF/fr;
else
    frameTimes = frameTimes(:); nft = numel(frameTimes);
    onset = frameTimes(min(onF, nft-1) + 1);
    offset = nan(n,1); ok = offF < nft;
    offset(ok) = frameTimes(offF(ok)+1);
    offset(~ok) = frameTimes(end) + 1/fr;
end

T = table((1:n)', cnd(:), x(:), y(:), onF, onset, offset, complete, ...
    'VariableNames',{'flash','cnd','x','y','onsetFrame','onset','offset','complete'});
T = T(started,:);
end

function v = asNum(v)
if ischar(v) || isstring(v), v = str2num(char(v)); end %#ok<ST2NM>
v = double(v(:)');
end

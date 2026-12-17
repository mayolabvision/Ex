function result = ex_activeFixation_rfSeq(e)
% ex file: ex_activeFixation_rfSeq
%
% Active fixation RF mapping where all of a trial's dot flashes are sent to
% the display in ONE command and played back-to-back on the display's own
% frame clock (stim class 'rfseq', see stim/stim_rfseq.m). There is a single
% STIM_ON / STIM_OFF per trial, so frameCount can be 1.
%
% Each element of e is one flash (one condition = one grid position), in
% the order runex picked them. Conditions/blocks work exactly as in
% ex_activeFixation (nStimPerFix flashes per trial, block randomized).
%
% XML REQUIREMENTS (per flash, can vary by condition)
% xpos, ypos: dot center in pixels relative to screen center (+y is up)
% dotrad: dot radius in pixels
% colorR, colorG, colorB: dot color
% (per trial, taken from e(1))
% frameCount: frames each flash stays on (>=1)
% isiFrames: blank frames between flashes (default 0)
% fixX, fixY, fixRad, fixColor, timeToFix, preStimFix, noFixTimeout
% saccadeInitiate (0 = no saccade), saccadeDir, saccadeLength,
% saccadeTime, stayOnTarget, InterTrialPause, fixJuice (optional)
%
% DATA FILE: right before STIM_ON this sends one struct (sendStruct) with
% vectors in display order, so flash k is element k of each:
%   rfX, rfY, rfRad, rfColorR, rfColorG, rfColorB, rfCnd,
%   rfOnsetFrame (frames after STIM_ON, 0-based), rfDurFrames,
%   rfFrameRate (Hz, measured by showex)
% and after the stimulus ends (or is cut off):
%   rfFramesShown (frames actually drawn), rfNumShown (flashes that started)
% Flash k onset ~= time(STIM_ON) + rfOnsetFrame(k)/rfFrameRate. The
% photodiode (tied to obj 2) goes white on frame 0 and then toggles every
% frame, so the diode trace gives frame-exact times. See getRFflashes.m.
%
% 2026/12/17 KK Noneman / Claude - created from ex_activeFixation

    global params codes;

    objID = 2;
    % obj 1 is fix spot, obj 2 is the flash sequence, diode attached to obj 2
    msg('set 1 oval 0 %i %i %i %i %i %i',[e(1).fixX e(1).fixY e(1).fixRad e(1).fixColor(1) e(1).fixColor(2) e(1).fixColor(3)]);
    msg(['diode ' num2str(objID)]);
    msgAndWait('ack');

    frameRate = getFrameRate();

    %% build this trial's flash schedule (control side decides everything)
    nFlash = numel(e);
    fc = e(1).frameCount;
    if isfield(e(1),'isiFrames'), isi = e(1).isiFrames; else, isi = 0; end
    fc = round(fc); isi = round(isi);
    assert(fc>=1 && isi>=0,'ex_activeFixation_rfSeq: frameCount must be >=1 and isiFrames >=0');

    rf = struct();
    rf.rfX = round([e.xpos]);
    rf.rfY = round([e.ypos]);
    rf.rfRad = round([e.dotrad]);
    rf.rfColorR = round([e.colorR]);
    rf.rfColorG = round([e.colorG]);
    rf.rfColorB = round([e.colorB]);
    rf.rfCnd = [e.currentCnd];
    rf.rfOnsetFrame = (0:nFlash-1)*(fc+isi);
    rf.rfDurFrames = fc*ones(1,nFlash);
    rf.rfFrameRate = frameRate;
    totalFrames = nFlash*fc + (nFlash-1)*isi;

    perFlash = [rf.rfX; rf.rfY; rf.rfRad; rf.rfColorR; rf.rfColorG; rf.rfColorB];
    setStr = sprintf('set %i rfseq %i %i %i %s',objID,fc,isi,nFlash,sprintf('%i ',perFlash(:)));
    setStr = deblank(setStr);
    % matlabUDP2 messages are limited to 2000 bytes (MAX_NUM_BYTES)
    assert(numel(setStr) < 1990, ...
        'ex_activeFixation_rfSeq: set command is %i chars (limit ~1990). Lower nStimPerFix.',numel(setStr));

    %% fixation
    if isfield(e(1),'isi')
        pause(e(1).isi/1000);
    end

    msgAndWait('obj_on 1');
    sendCode(codes.FIX_ON);

    if ~waitForFixation(e(1).timeToFix,e(1).fixX,e(1).fixY,params.fixWinRad)
        % failed to achieve fixation
        sendCode(codes.IGNORED);
        msgAndWait('all_off');
        sendCode(codes.FIX_OFF);
        result = codes.IGNORED;
        return;
    end

    sendCode(codes.FIXATE);
    if isfield(e(1),'fixJuice')
        if rand < e(1).fixJuice, giveJuice(1); end
    end

    % send the sequence to the display now so it is ready during preStimFix
    msg(setStr);

    if ~waitForMS(e(1).preStimFix,e(1).fixX,e(1).fixY,params.fixWinRad)
        % broke fixation before the sequence started
        sendCode(codes.BROKE_FIX);
        msgAndWait('all_off');
        sendCode(codes.FIX_OFF);
        waitForMS(e(1).noFixTimeout);
        result = codes.BROKE_FIX;
        return;
    end

    %% play the whole sequence: one STIM_ON, one STIM_OFF
    sendStruct(rf);
    msgAndWait(['obj_on ' num2str(objID)]);
    sendCode(codes.STIM_ON);

    result = ones(1,nFlash);
    if ~waitForDisplay(e(1).fixX,e(1).fixY,params.fixWinRad,objID)
        % failed to keep fixation partway through the sequence
        sendCode(codes.BROKE_FIX);
        msgAndWait('all_off');
        sendCode(codes.STIM_OFF);
        sendCode(codes.FIX_OFF);
        framesShown = queryFramesShown(objID);
        nStarted = sum(rf.rfOnsetFrame < framesShown);
        nCompleted = sum(rf.rfOnsetFrame + rf.rfDurFrames <= framesShown);
        sendStruct(struct('rfFramesShown',framesShown,'rfNumShown',nStarted));
        % flashes that fully played count as done; the rest get retried
        firstBad = min(nCompleted+1,nFlash);
        result(firstBad:end) = codes.BROKE_FIX;
        waitForMS(e(1).noFixTimeout);
        return;
    end
    sendCode(codes.STIM_OFF);
    sendStruct(struct('rfFramesShown',totalFrames,'rfNumShown',nFlash));

    %% optional saccade to a target (same as ex_activeFixation)
    theta = deg2rad(e(end).saccadeDir);
    newX = round(e(end).saccadeLength * cos(theta)) + e(end).fixX;
    newY = round(e(end).saccadeLength * sin(theta)) + e(end).fixY;
    msg('set 1 oval 0 %i %i %i %i %i %i',[newX newY e(1).fixRad e(1).fixColor(1) e(1).fixColor(2) e(1).fixColor(3)]);
    sendCode(codes.FIX_MOVE);

    if (e(1).saccadeInitiate > 0) % in case you don't want to have a saccade

        if params.recenterFixWin
            newFixWinRad = params.sacWinRad;
        else
            newFixWinRad = params.fixWinRad;
        end

        if waitForMS(e(1).saccadeInitiate,e(1).fixX,e(1).fixY,newFixWinRad,'recenterFlag',params.recenterFixWin)
            % didn't leave fixation window
            sendCode(codes.NO_CHOICE);
            msgAndWait('all_off');
            sendCode(codes.FIX_OFF);
            if numel(result)==1
                result = codes.NO_CHOICE;
            else
                result = [result codes.NO_CHOICE];
            end
            return;
        end

        sendCode(codes.SACCADE);

        if ~waitForFixation(e(1).saccadeTime,newX,newY,params.targWinRad)
            % didn't reach target
            sendCode(codes.NO_CHOICE);
            msgAndWait('all_off');
            sendCode(codes.FIX_OFF);
            if numel(result)==1
                result = codes.NO_CHOICE;
            else
                result = [result codes.NO_CHOICE];
            end
            return;
        end

        if ~waitForMS(e(1).stayOnTarget,newX,newY,params.targWinRad)
            % didn't stay on target long enough
            sendCode(codes.BROKE_TARG);
            msgAndWait('all_off');
            sendCode(codes.FIX_OFF);
            if numel(result)==1
                result = codes.BROKE_TARG;
            else
                result = [result codes.BROKE_TARG];
            end
            return;
        end

    else
        if numel(result)==1
            result = codes.CORRECT;
        else
            result = [result(1:end-1) codes.CORRECT];
        end
    end

    sendCode(codes.FIXATE);
    sendCode(codes.CORRECT);
    msgAndWait('all_off'); % turn off fix spot before reward
    sendCode(codes.FIX_OFF);
    sendCode(codes.REWARD);
    giveJuice();

    if isfield(e(1),'InterTrialPause')
        waitForMS(e(1).InterTrialPause(1));
    end
end

function frameRate = getFrameRate()
% ask showex for its measured flip interval once and remember it
    persistent fr
    if isempty(fr)
        msg('framerate');
        start = tic;
        while isempty(fr)
            s = waitFor(1);
            ifi = str2double(strtok(s));
            if ~isnan(ifi) && ifi > 0, fr = 1/ifi; end
            if toc(start) > 2
                error('ex_activeFixation_rfSeq:noFrameRate','No frame rate reply from showex');
            end
        end
    end
    frameRate = fr;
end

function n = queryFramesShown(objID)
% ask showex how many frames of the sequence it drew. showex evaluates the
% string and sends back s1 as its return receipt ('rfshown <n>').
    msg(['eval_str s1=[''rfshown '' num2str(objects{' num2str(objID) '}.framesDrawn)];']);
    start = tic;
    n = NaN;
    while toc(start) < 1
        [t, rest] = strtok(waitFor(1));
        if strcmp(t,'rfshown')
            n = str2double(rest);
            break;
        end
    end
end

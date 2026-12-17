function result = ex_activeFixation_rfSeq(e)
% ex file: ex_activeFixation_rfSeq
%
% Active fixation RF mapping where all of a trial's dot flashes are sent to
% the display at the start of the trial (split into as many UDP messages as
% needed, see stim_rfseqadd.m) and played back-to-back on the display's own
% frame clock (stim class 'rfseq', see stim/stim_rfseq.m). There is a single
% STIM_ON / STIM_OFF per trial, so frameCount can be 1.
%
% Each element of e is one flash (one condition = one grid position).
% Conditions/blocks work as in ex_activeFixation (nStimPerFix flashes per
% trial, block randomized). If nStimPerFix is bigger than the number of
% positions runex hands the trial, the ex file adds whole extra passes
% (nStimPerFix / positions, rounded down). Flashes are played as passes:
% every position once per pass, each pass shuffled, and never the same
% position twice in a row.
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
% DATA FILE: same as other tasks - runex sends each condition's code and
% parameters (xpos, ypos, ...) before the trial, in a random order, and with
% one pass per trial the dots are shown in exactly that order. The ex file
% only adds one tiny struct at the end of the trial:
%   rfFramesShown  frames that actually played (less than the full
%                  sequence if he broke fixation)
%   rfFrameRate    refresh rate measured by showex (Hz)
%   rfCnd          ONLY if the trial had extra passes: condition number of
%                  each flash in display order
% frameCount and isiFrames are in the session parameters. Flash k starts
% (k-1)*(frameCount+isiFrames) frames after STIM_ON, so
% onset ~= time(STIM_ON) + that / rfFrameRate. The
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
    nCnd = numel(e);
    fc = e(1).frameCount;
    if isfield(e(1),'isiFrames'), isi = e(1).isiFrames; else, isi = 0; end
    fc = round(fc); isi = round(isi);
    assert(fc>=1 && isi>=0,'ex_activeFixation_rfSeq: frameCount must be >=1 and isiFrames >=0');

    % Extra passes: runex never hands a trial more conditions than are left
    % in the block, so with a small grid (or the leftover trial at the end of
    % a block) the trial can get fewer positions than nStimPerFix. Then we
    % repeat the positions we got in whole extra passes, up to nStimPerFix.
    % E.g. 10x10 grid, nStimPerFix 300 -> 3 passes of the 100 positions.
    nPasses = 1;
    if isfield(e(1),'nStimPerFix')
        nPasses = max(1, floor(e(1).nStimPerFix / nCnd));
    end
    eAll = repmat(e(:)',1,nPasses);
    cndIdx = repmat(1:nCnd,1,nPasses); % which element of e each flash came from
    nFlash = numel(eAll);

    % Display order: split the flashes into passes where each position
    % appears at most once per pass, shuffle each pass, and never show the
    % same position on two consecutive flashes (see passOrder below).
    % order(k) is the index into eAll of the k-th flash.
    [order, passNum] = passOrder([eAll.currentCnd]);
    eD = eAll(order);

    rf = struct();
    rf.rfX = round([eD.xpos]);
    rf.rfY = round([eD.ypos]);
    rf.rfRad = round([eD.dotrad]);
    rf.rfColorR = round([eD.colorR]);
    rf.rfColorG = round([eD.colorG]);
    rf.rfColorB = round([eD.colorB]);
    rf.rfCnd = [eD.currentCnd];
    rf.rfPass = passNum;
    rf.rfOnsetFrame = (0:nFlash-1)*(fc+isi);
    rf.rfDurFrames = fc*ones(1,nFlash);
    rf.rfFrameRate = frameRate;
    totalFrames = nFlash*fc + (nFlash-1)*isi;

    % The list is split into several messages because a matlabUDP2 message
    % holds at most 2000 bytes (MAX_NUM_BYTES): the first goes with the
    % 'rfseq' header, the rest are appended with 'rfseqadd'.
    perFlash = [rf.rfX; rf.rfY; rf.rfRad; rf.rfColorR; rf.rfColorG; rf.rfColorB];
    maxChars = 1900;
    setMsgs = {};
    cur = sprintf('set %i rfseq %i %i %i',objID,fc,isi,nFlash);
    for k = 1:nFlash
        entry = sprintf(' %i',perFlash(:,k));
        if numel(cur) + numel(entry) > maxChars
            setMsgs{end+1} = cur; %#ok<AGROW>
            cur = sprintf('set %i rfseqadd',objID);
        end
        cur = [cur entry]; %#ok<AGROW>
    end
    setMsgs{end+1} = cur;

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
    for mx = 1:numel(setMsgs)
        msg(setMsgs{mx});
    end

    if ~waitForMS(e(1).preStimFix,e(1).fixX,e(1).fixY,params.fixWinRad)
        % broke fixation before the sequence started
        sendCode(codes.BROKE_FIX);
        msgAndWait('all_off');
        sendCode(codes.FIX_OFF);
        waitForMS(e(1).noFixTimeout);
        result = codes.BROKE_FIX;
        return;
    end

    %% make sure showex got the whole list, then play it: one STIM_ON, one STIM_OFF
    nReceived = queryObjField(objID,'nReceived');
    if nReceived ~= nFlash
        error('ex_activeFixation_rfSeq:incompleteList', ...
            'showex received %g of %i flashes for this trial',nReceived,nFlash);
    end
    msgAndWait(['obj_on ' num2str(objID)]);
    sendCode(codes.STIM_ON);

    result = ones(1,nCnd);
    if ~waitForDisplay(e(1).fixX,e(1).fixY,params.fixWinRad,objID)
        % failed to keep fixation partway through the sequence
        sendCode(codes.BROKE_FIX);
        msgAndWait('all_off');
        sendCode(codes.STIM_OFF);
        sendCode(codes.FIX_OFF);
        framesShown = queryObjField(objID,'framesDrawn');
        nStarted = sum(rf.rfOnsetFrame < framesShown);
        nCompleted = sum(rf.rfOnsetFrame + rf.rfDurFrames <= framesShown);
        sendStruct(rfLogStruct(rf,fc,isi,framesShown,nStarted));
        % A position counts as done only if all of its flashes this trial
        % fully played; the rest get retried by runex. result is indexed like
        % e (runex's order), so map back through order and cndIdx.
        notDone = (nCompleted+1):nFlash;
        if isempty(notDone), notDone = nFlash; end % break after the last flash: still record it
        result(unique(cndIdx(order(notDone)))) = codes.BROKE_FIX;
        waitForMS(e(1).noFixTimeout);
        return;
    end
    sendCode(codes.STIM_OFF);
    % log the sequence when this function exits (after reward or any later
    % failure), not now, so the saccade/reward isn't delayed
    rfLog = rfLogStruct(rf,fc,isi,totalFrames,nFlash);
    logOnExit = onCleanup(@() sendStruct(rfLog)); %#ok<NASGU>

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

function v = queryObjField(objID, field)
% ask showex for a numeric field of one of its objects. showex evaluates the
% string and sends back s1 as its return receipt ('rfquery <value>').
    msg(['eval_str s1=[''rfquery '' num2str(objects{' num2str(objID) '}.' field ')];']);
    start = tic;
    v = NaN;
    while toc(start) < 1
        [t, rest] = strtok(waitFor(1));
        if strcmp(t,'rfquery')
            v = str2double(rest);
            break;
        end
    end
end

function [order, passNum] = passOrder(cnd)
% Split flashes into passes (each condition at most once per pass), shuffle
% each pass, and avoid the same condition on two consecutive flashes.
%   cnd     : condition number of each flash, in runex's order
%   order   : display order, as indices into cnd
%   passNum : pass number of each displayed flash
    n = numel(cnd);
    if numel(unique(cnd)) == n
        % one pass: play in runex's order (already random), so the
        % condition codes runex sends each trial ARE the display order
        order = 1:n; passNum = ones(1,n);
        return;
    end
    occ = zeros(1,n);               % occurrence number of each flash's condition
    [u,~,ic] = unique(cnd);
    seen = zeros(1,numel(u));
    for i = 1:n
        seen(ic(i)) = seen(ic(i)) + 1;
        occ(i) = seen(ic(i));
    end
    order = zeros(1,0); passNum = zeros(1,0);
    for p = 1:max(occ)
        idx = find(occ == p);
        idx = idx(randperm(numel(idx)));
        % don't start this pass with the condition that ended the last one
        if ~isempty(order) && numel(idx) > 1 && cnd(idx(1)) == cnd(order(end))
            sw = randi(numel(idx)-1) + 1;
            idx([1 sw]) = idx([sw 1]);
        end
        order = [order idx]; %#ok<AGROW>
        passNum = [passNum p*ones(1,numel(idx))]; %#ok<AGROW>
    end
    % A leftover pass of one flash can still repeat the flash before it
    % (only when nStimPerFix is not a multiple of the number of positions).
    % Move any such flash to a random spot where both neighbors differ.
    k = 2;
    while k <= numel(order)
        if cnd(order(k)) == cnd(order(k-1))
            c = cnd(order(k));
            o = order(k); pn = passNum(k);
            order(k) = []; passNum(k) = [];
            dc = cnd(order);
            % slot j means insert before position j (j = numel+1 is the end)
            okSlot = false(1,numel(order)+1);
            for j = 1:numel(order)+1
                okSlot(j) = (j == 1 || dc(j-1) ~= c) && (j > numel(order) || dc(j) ~= c);
            end
            slots = find(okSlot);
            if isempty(slots), order = [order(1:k-1) o order(k:end)]; passNum = [passNum(1:k-1) pn passNum(k:end)]; k = k+1; continue; end
            j = slots(randi(numel(slots)));
            order = [order(1:j-1) o order(j:end)];
            passNum = [passNum(1:j-1) pn passNum(j:end)];
            k = 2; % rescan
        else
            k = k+1;
        end
    end
end

function out = rfLogStruct(rf, fc, isi, framesShown, nStarted) %#ok<INUSD>
% Keep the per-trial log tiny, like every other task: the positions are
% already in the data file from runex's usual per-condition codes, and
% frameCount/isiFrames are in the session parameters. Only add how many
% frames actually played and the measured frame rate. The flash order is
% only sent when the trial had extra passes (then it differs from runex's
% condition order).
    out = struct();
    out.rfFramesShown = framesShown;
    out.rfFrameRate = round(rf.rfFrameRate*1000)/1000;
    if any(rf.rfPass > 1)
        out.rfCnd = strtrim(sprintf('%d ', rf.rfCnd));
    end
end

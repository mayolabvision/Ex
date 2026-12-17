function stim_rfseq(optstr,w,objID,arg)
%function stim_rfseq(optstr,w,objID,arg)
%
% showex helper function for 'rfseq' stim class: a whole sequence of RF
% mapping dot flashes played back-to-back on the display computer's own
% frame clock (like a movie, but drawn on the fly - no movie files).
%
% The control computer picks the positions and sends the full list, then
% turns the object on once. Flash k (1-based) is drawn on frames
% (k-1)*(fc+isi) through (k-1)*(fc+isi)+fc-1 (0-based frames after obj_on),
% with isi blank frames between flashes. The object turns itself off after
% the last flash and showex sends 'done <objID>'.
%
% Long lists do not fit in one UDP message (2000 bytes), so the list can be
% split: the first chunk comes with 'set <id> rfseq ...' and the rest with
% 'set <id> rfseqadd ...' (see stim_rfseqadd.m), which appends to this
% object.
%
% set command arguments (all integers, pixels, y up is positive):
%   fc isi nFlash  x1 y1 rad1 R1 G1 B1  x2 y2 rad2 R2 G2 B2 ...
%       fc      frames each flash stays on (>=1)
%       isi     blank frames between flashes (>=0)
%       nFlash  TOTAL number of flashes in the sequence (all chunks)
%   followed by any number (0..nFlash) of 6-number flash entries.
%
% objects{objID}.nReceived is how many flash entries have arrived, and
% objects{objID}.framesDrawn counts every frame drawn since obj_on (NOT reset
% by showex), so the control side can check the list arrived and ask how far
% the sequence got after a broken fixation (see ex_activeFixation_rfSeq.m).
%
% 2026/12/17 KK Noneman / Claude - created

global objects;
global sv;

if strcmp(optstr,'setup')
    a = sscanf(arg,'%i');
    fc = a(1);
    isi = a(2);
    nFlash = a(3);
    assert(fc>=1 && isi>=0 && nFlash>=1,'stim_rfseq: bad fc/isi/nFlash');

    stimname = mfilename;
    objects{objID} = struct('type',stimname(6:end),'frame',0, ...
        'fc',nFlash*fc + (nFlash-1)*isi, ...
        'flashFrames',fc,'period',fc+isi,'nFlash',nFlash,'nReceived',0, ...
        'rects',zeros(4,nFlash),'cols',zeros(3,nFlash),'framesDrawn',0);
    stim_rfseq('append',w,objID,a(4:end));
elseif strcmp(optstr,'append')
    % arg here is a numeric vector of 6-number flash entries
    f = reshape(arg(:),6,[])'; % one row per flash: x y rad R G B
    o = objects{objID};
    idx = o.nReceived + (1:size(f,1));
    assert(isempty(idx) || idx(end) <= o.nFlash,'stim_rfseq: more flashes received than declared');
    cx = sv.midScreen(1) + f(:,1);
    cy = sv.midScreen(2) - f(:,2); % flip y so '-' is down
    r = f(:,3);
    objects{objID}.rects(:,idx) = [cx-r cy-r cx+r cy+r]';
    objects{objID}.cols(:,idx) = f(:,4:6)';
    objects{objID}.nReceived = o.nReceived + size(f,1);
elseif strcmp(optstr,'display')
    o = objects{objID};
    k = floor(o.frame/o.period) + 1;          % which flash slot we are in
    if k <= o.nReceived && mod(o.frame,o.period) < o.flashFrames
        Screen(w,'FillOval',o.cols(:,k),o.rects(:,k));
    end
    objects{objID}.framesDrawn = o.framesDrawn + 1;
elseif strcmp(optstr,'cleanup')
    % nothing necessary for this stim class
else
    error('Invalid option string passed into stim_*.m function');
end

function stim_rfseq(optstr,w,objID,arg)
%function stim_rfseq(optstr,w,objID,arg)
%
% showex helper function for 'rfseq' stim class: a whole sequence of RF
% mapping dot flashes played back-to-back on the display computer's own
% frame clock (like a movie, but drawn on the fly - no movie files).
%
% The control computer picks the positions and sends the full list in ONE
% set command, then turns the object on once. Flash k (1-based) is drawn on
% frames  (k-1)*(fc+isi)  through  (k-1)*(fc+isi)+fc-1  (0-based frames
% after obj_on), with isi blank frames between flashes. The object turns
% itself off after the last flash and showex sends 'done <objID>'.
%
% set command arguments (all integers, pixels, y up is positive):
%   fc isi nFlash  x1 y1 rad1 R1 G1 B1  x2 y2 rad2 R2 G2 B2 ...
%       fc      frames each flash stays on (>=1)
%       isi     blank frames between flashes (>=0)
%       nFlash  number of flashes that follow
%
% objects{objID}.framesDrawn counts every frame drawn since obj_on and is
% NOT reset by showex, so the control side can ask how far the sequence got
% after a broken fixation (see ex_activeFixation_rfSeq.m).
%
% 2026/12/17 KK Noneman / Claude - created

global objects;
global sv;

if strcmp(optstr,'setup')
    a = sscanf(arg,'%i');
    fc = a(1);
    isi = a(2);
    nFlash = a(3);
    f = reshape(a(4:3+6*nFlash),6,nFlash)'; % one row per flash: x y rad R G B
    assert(fc>=1 && isi>=0 && nFlash>=1,'stim_rfseq: bad fc/isi/nFlash');

    period = fc+isi;
    totalFrames = nFlash*fc + (nFlash-1)*isi;

    % precompute the drawing rects (screen coords, y flipped so '-' is down)
    cx = sv.midScreen(1) + f(:,1);
    cy = sv.midScreen(2) - f(:,2);
    r = f(:,3);
    rects = [cx-r cy-r cx+r cy+r]'; % 4 x nFlash, the form FillOval takes

    stimname = mfilename;
    objects{objID} = struct('type',stimname(6:end),'frame',0,'fc',totalFrames, ...
        'flashFrames',fc,'period',period,'nFlash',nFlash, ...
        'rects',rects,'cols',f(:,4:6)','framesDrawn',0);
elseif strcmp(optstr,'display')
    o = objects{objID};
    k = floor(o.frame/o.period) + 1;          % which flash slot we are in
    if k <= o.nFlash && mod(o.frame,o.period) < o.flashFrames
        Screen(w,'FillOval',o.cols(:,k),o.rects(:,k));
    end
    objects{objID}.framesDrawn = o.framesDrawn + 1;
elseif strcmp(optstr,'cleanup')
    % nothing necessary for this stim class
else
    error('Invalid option string passed into stim_*.m function');
end

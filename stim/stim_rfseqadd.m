function stim_rfseqadd(optstr,w,objID,arg)
%function stim_rfseqadd(optstr,w,objID,arg)
%
% Appends more flashes to an existing 'rfseq' object (see stim_rfseq.m).
% Used because one UDP message holds at most 2000 bytes (~85 flashes).
%   set <id> rfseqadd  x1 y1 rad1 R1 G1 B1  x2 y2 rad2 R2 G2 B2 ...
% The object keeps type 'rfseq', so showex displays it with stim_rfseq.
%
% 2026/12/17 KK Noneman / Claude - created

if strcmp(optstr,'setup')
    stim_rfseq('append',w,objID,sscanf(arg,'%i'));
elseif strcmp(optstr,'display') || strcmp(optstr,'cleanup')
    % never called: the object's type stays 'rfseq'
else
    error('Invalid option string passed into stim_*.m function');
end

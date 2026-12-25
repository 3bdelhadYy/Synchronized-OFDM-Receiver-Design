function h = channel_profiles(name)
%CHANNEL_PROFILES Return a normalized fixed unit-energy multipath channel profile.
% Inputs: name (flat, short, medium, long, beyond_cp). Output: h (complex column).
if ~ischar(name) && ~isstring(name)
    error('channel:badProfile','channel profile name must be a string.');
end
switch lower(char(name))
    case 'flat'
        h = 1+0i;
    case 'short'
        h = [1+0i;0.25*exp(0.2i);zeros(1,1);0.15*exp(-0.4i);0.45*exp(0.7i)];
    case 'medium'
        h = [1+0i;zeros(3,1);0.35*exp(0.5i);zeros(3,1);0.55*exp(-0.8i)];
    case 'long'
        h = [1+0i;zeros(3,1);0.35*exp(0.6i);zeros(10,1);0.25*exp(-1.0i)];
    case 'beyond_cp'
        h = [1+0i;zeros(3,1);0.35*exp(0.6i);zeros(10,1);0.25*exp(-1.0i);zeros(8,1);0.50*exp(1.2i)];
    otherwise
        error('channel:badProfile','unknown channel profile "%s".',char(name));
end
h = h(:);
h = h/norm(h);
end

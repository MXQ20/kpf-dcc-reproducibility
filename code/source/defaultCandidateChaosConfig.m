function config = defaultCandidateChaosConfig(systemName)
%DEFAULTCANDIDATECHAOSCONFIG Reproducible candidate-source configuration.
%   CONFIG = DEFAULTCANDIDATECHAOSCONFIG(SYSTEMNAME) returns a candidate
%   configuration for either "henon" or "lorenz".  A system name is
%   mandatory on purpose: this module does not silently select the chaos
%   generator used by the paper.

systemName = lower(string(systemName));
mustBeMember(systemName, ["henon", "lorenz"]);

moduleDirectory = fileparts(mfilename('fullpath'));

config = struct();
config.moduleVersion = 'chaos-replacement-v2.0.0-candidate';
config.systemName = char(systemName);
config.candidateOnly = true;
config.scientificSelectionStatus = 'UNSELECTED_CANDIDATE';
config.outputRoot = fullfile(moduleDirectory, 'output');
config.saveOutput = true;
config.writeCsvAudit = true;

% These source-organization settings intentionally match the locked
% Step-12 interface.  They are not target-network nodes.
config.randomSeed = 20260807;
config.numberOfSourceNodes = 100;
config.numberOfClusters = 4;
config.burnInIterations = 1200;
config.couplingScanBurnInIterations = 1200;
config.scanRecordLength = 1500;
config.finalRecordLength = 3000;
config.lyapunovBurnInIterations = 2000;
config.lyapunovRecordLength = 30000;

config.strictSynchronizationErrorThreshold = 1.0e-8;
config.minimumBetweenClusterSeparation = 0.05;
config.minimumWithinClusterCorrelation = 0.99;
config.maximumBetweenClusterAbsoluteCorrelation = 0.10;
config.maximumIndependentAbsoluteCorrelation = 0.10;
config.minimumUniqueFraction = 0.99;
config.numericalTolerance = 1.0e-12;
config.etaValues = (0.10:0.05:0.30).';

switch systemName
    case "henon"
        config.systemFamily = 'two-dimensional discrete map';
        config.systemParameters = struct('a', 1.4, 'b', 0.3);
        config.couplingStrength = 24 / 25;
        config.couplingGrid = config.couplingStrength;
        config.couplingParameterName = 'epsilon';
        config.couplingStrengthStatus = 'PREREGISTERED_EXACT_CANCELLATION';
        config.integrationStep = NaN;
        config.sampleStride = 1;
        config.initialConditionRanges = struct( ...
            'x', [-0.5, 0.5], ...
            'y', [-0.1, 0.1], ...
            'z', [NaN, NaN]);
        config.equations = { ...
            'f_x = 1 - a*x^2 + y'; ...
            'y_next = b*x'; ...
            'x_next = ((1-epsilon)I + epsilon*P_s)*f_x'};
        config.lyapunovTimeUnit = 'per map iteration';

    case "lorenz"
        config.systemFamily = 'three-dimensional continuous-time flow';
        config.systemParameters = struct( ...
            'sigma', 10.0, 'rho', 28.0, 'beta', 8.0 / 3.0);
        % The smallest source-valid value is selected on this frozen grid.
        % No cascade or controller output enters the selection.
        config.couplingStrength = NaN;
        config.couplingGrid = 0:2:40;
        config.couplingParameterName = 'kappa';
        config.couplingStrengthStatus = ...
            'PREREGISTERED_MINIMUM_SOURCE_VALID_GRID_VALUE';
        config.integrationStep = 0.01;
        config.sampleStride = 5;
        config.initialConditionRanges = struct( ...
            'x', [-15.0, 15.0], ...
            'y', [-20.0, 20.0], ...
            'z', [5.0, 35.0]);
        config.equations = { ...
            'dx/dt = sigma*(y-x) + kappa*(P_s*x-x)'; ...
            'dy/dt = x*(rho-z)-y'; ...
            'dz/dt = x*y-beta*z'};
        config.lyapunovTimeUnit = 'per continuous-time unit';
end
end

%% STEP 18: FIVE-SIGNAL-SOURCE ABLATION UNDER HIGH-RESPONSE PLACEMENT
% Release: 2026-08-03, directly runnable in MATLAB R2025a.
% This script compares five spatial organizations of a matched marginal:
%   1) Random samples;
%   2) one chaotic trajectory multiplexed by nodewise circular phase shifts;
%   3) independent chaotic trajectories;
%   4) one fully synchronized chaotic trajectory;
%   5) four-cluster synchronized chaotic trajectories (proposed source).
%
% All signals inherit the same bounded, zero-mean, unit-RMS nodewise
% empirical marginal from Step 14.  The target networks and preregistered
% HIGH-response groups are loaded from Step 17/17B.  Only the signal source
% changes.  OD demand is normalized to the same total before every failure,
% the disturbance is frozen throughout each cascade, and capacity is fixed
% from the undisturbed intact network.
%
% IMPORTANT NEGATIVE CONTROL
% Under fixed-total OD normalization, a fully synchronized node signal is a
% spatially common multiplier.  It cancels analytically and therefore cannot
% change any OD pair.  Its zero effect is a code/model negative control, not
% primary evidence that cluster-sync chaos is innovative or superior.

clearvars;
clc;
close all;

%% 1. Preregistered configuration
capacityMargin = 0.20;                 % paper symbol: alpha
etaValues = (0.10:0.05:0.30).';        % disturbance strength
referenceEta = 0.20;
snapshotCount = 72;
highResponseMappingIndex = 1;
phaseAssignmentSeed = 20260818;
bootstrapSeed = 20260819;
bootstrapRepeats = 20000;
numericalTolerance = 1.0e-10;
checkpointVersion = 'Step18-v1.0.0';

signalLabels = { ...
    'Random'; ...
    'Single-chaos multiplexed'; ...
    'Independent chaos'; ...
    'Fully synchronized chaos'; ...
    'Cluster-sync chaos'};
signalShortLabels = {'Random', 'Single-mux', 'Independent', ...
    'Full-sync NC', 'Cluster-sync'};
numberOfSignals = numel(signalLabels);
clusterSyncSignalIndex = 5;
fullSyncSignalIndex = 4;
baselineSignalIndices = 1:4;

scriptDirectory = fileparts(mfilename('fullpath'));
if isempty(scriptDirectory)
    scriptDirectory = pwd;
end
userProfile = getenv('USERPROFILE');
step14Candidates = { ...
    fullfile(scriptDirectory, 'Step14_OD_demand_injection_and_routing_response.mat'), ...
    fullfile(userProfile, 'Downloads', ...
    'Step14_OD_demand_injection_output', ...
    'Step14_OD_demand_injection_and_routing_response.mat')};
step17Candidates = { ...
    fullfile(scriptDirectory, ...
    'Step17b_multitopology_alignment_cascade_strengthened.mat'), ...
    fullfile(userProfile, 'Downloads', ...
    'Step17b_multitopology_alignment_cascade_strengthened_output', ...
    'Step17b_multitopology_alignment_cascade_strengthened.mat'), ...
    fullfile(userProfile, 'Downloads', ...
    'Step17_multitopology_alignment_cascade_output', ...
    'Step17_multitopology_alignment_cascade_ensemble.mat'), ...
    fullfile(scriptDirectory, ...
    'Step17_multitopology_alignment_cascade_ensemble.mat')};

step14File = resolveFirstExistingInput(step14Candidates, ...
    'Select the Step 14 MAT file');
step17File = resolveFirstExistingInput(step17Candidates, ...
    'Select the completed Step 17 or Step 17B MAT file');
fprintf('Step-14 source file          : %s\n', step14File);
fprintf('Step-17 ensemble file        : %s\n', step17File);
outputDirectory = fullfile(scriptDirectory, ...
    'Step18_five_signal_source_ablation_cascade_output');
checkpointDirectory = fullfile(outputDirectory, 'checkpoints');
if ~isfolder(outputDirectory), mkdir(outputDirectory); end
if ~isfolder(checkpointDirectory), mkdir(checkpointDirectory); end

%% 2. Load only preregistered source signals, networks, and HIGH mapping
sourceData = load(step14File, ...
    'rankMatchedSourceTemplates', 'sourceClusterID');
assert(isfield(sourceData, 'rankMatchedSourceTemplates') && ...
    isfield(sourceData, 'sourceClusterID'), ...
    'The Step 14 MAT file lacks required source variables.');
rankMatchedSourceTemplates = double( ...
    sourceData.rankMatchedSourceTemplates);
sourceClusterID = double(sourceData.sourceClusterID(:));
[numberOfSourceNodes, sourceRecordLength, numberOfRegimes] = ...
    size(rankMatchedSourceTemplates);
assert(numberOfRegimes >= 4, ...
    'Step 14 must contain Random/Common/Independent/Cluster-sync regimes.');

networkData = load(step17File, 'networkAdjacency', ...
    'targetClusterAssignments', 'snapshotIndices', ...
    'snapshotClusterPermutation', 'analysisConfiguration');
assert(isfield(networkData, 'networkAdjacency') && ...
    isfield(networkData, 'targetClusterAssignments'), ...
    'The Step 17 MAT file lacks networks or target cluster assignments.');
networkAdjacency = networkData.networkAdjacency;
targetClusterAssignments = networkData.targetClusterAssignments;
numberOfTopologies = size(networkAdjacency, 1);
realizationsPerTopology = size(networkAdjacency, 2);
assert(size(targetClusterAssignments, 1) == numberOfTopologies && ...
    size(targetClusterAssignments, 2) == realizationsPerTopology && ...
    size(targetClusterAssignments, 3) >= highResponseMappingIndex, ...
    'The Step 17 HIGH-response mapping array has incompatible dimensions.');

if isfield(networkData, 'analysisConfiguration') && ...
        isfield(networkData.analysisConfiguration, 'topologyLabels')
    topologyLabels = cellstr(string( ...
        networkData.analysisConfiguration.topologyLabels(:)));
else
    defaultTopologyLabels = {'ER'; 'WS'; 'BA'};
    assert(numberOfTopologies <= numel(defaultTopologyLabels), ...
        'Topology labels are unavailable in the Step 17 MAT file.');
    topologyLabels = defaultTopologyLabels(1:numberOfTopologies);
end
assert(numel(topologyLabels) == numberOfTopologies, ...
    'The topology-label count is inconsistent with the network array.');

firstAdjacency = networkAdjacency{1, 1};
assert(~isempty(firstAdjacency) && size(firstAdjacency, 1) == ...
    size(firstAdjacency, 2), 'The first target adjacency is invalid.');
numberOfNodes = size(firstAdjacency, 1);
assert(numberOfSourceNodes == numberOfNodes, ...
    'Step 18 requires equal source and target node counts.');
numberOfODPairs = numberOfNodes * (numberOfNodes - 1) ./ 2;

sourceClusterLabels = unique(sourceClusterID, 'sorted');
sourceClusterCount = numel(sourceClusterLabels);
assert(sourceClusterCount == 4, ...
    'Step 18 is preregistered for four source clusters.');
assert(mod(numberOfNodes, sourceClusterCount) == 0, ...
    'The target node count must be divisible by four.');
targetGroupSize = numberOfNodes ./ sourceClusterCount;
sourceClusterSizes = arrayfun(@(label) ...
    sum(sourceClusterID == label), sourceClusterLabels);
assert(all(sourceClusterSizes == targetGroupSize), ...
    'The four source clusters must be balanced.');

if isfield(networkData, 'snapshotIndices') && ...
        numel(networkData.snapshotIndices) == snapshotCount
    snapshotIndices = double(networkData.snapshotIndices(:).');
else
    snapshotIndices = unique(round(linspace(1, sourceRecordLength, ...
        snapshotCount)), 'stable');
end
assert(numel(snapshotIndices) == snapshotCount && ...
    all(snapshotIndices >= 1 & snapshotIndices <= sourceRecordLength), ...
    'The 72 source snapshot indices are invalid.');

if isfield(networkData, 'snapshotClusterPermutation') && ...
        isequal(size(networkData.snapshotClusterPermutation), ...
        [snapshotCount, sourceClusterCount])
    snapshotClusterPermutation = double( ...
        networkData.snapshotClusterPermutation);
else
    allClusterPermutations = perms(1:sourceClusterCount);
    assert(mod(snapshotCount, size(allClusterPermutations, 1)) == 0, ...
        'Snapshot count must be a multiple of 4!.');
    snapshotClusterPermutation = repmat(allClusterPermutations, ...
        snapshotCount ./ size(allClusterPermutations, 1), 1);
end
verifyPermutationSchedule(snapshotClusterPermutation, ...
    sourceClusterCount);

%% 3. Construct five matched-marginal signal sources
% Step-14 regime order is Random, Common, Independent, Cluster-sync.
sourceSignalTemplates = zeros(numberOfNodes, sourceRecordLength, ...
    numberOfSignals);
sourceSignalTemplates(:, :, 1) = rankMatchedSourceTemplates(:, :, 1);
sourceSignalTemplates(:, :, 3) = rankMatchedSourceTemplates(:, :, 3);
sourceSignalTemplates(:, :, 5) = rankMatchedSourceTemplates(:, :, 4);

commonBaseTrajectory = reshape( ...
    rankMatchedSourceTemplates(1, :, 2), 1, []);
commonRegimeMismatch = max(abs( ...
    rankMatchedSourceTemplates(:, :, 2) - commonBaseTrajectory), [], 'all');
assert(commonRegimeMismatch < numericalTolerance, ...
    'Step-14 Common chaos is not fully synchronized.');
sourceSignalTemplates(:, :, 4) = repmat(commonBaseTrajectory, ...
    numberOfNodes, 1);

% Evenly spaced shifts cover the record uniformly; a fixed random
% permutation assigns those shifts to nodes without favoring a cluster.
evenPhaseOffsets = floor((0:(numberOfNodes - 1)) .* ...
    sourceRecordLength ./ numberOfNodes);
savedRngState = rng;
rng(phaseAssignmentSeed, 'twister');
nodePhaseOffsets = evenPhaseOffsets(randperm(numberOfNodes)).';
rng(savedRngState);
for nodeIndex = 1:numberOfNodes
    sourceSignalTemplates(nodeIndex, :, 2) = circshift( ...
        commonBaseTrajectory, [0, nodePhaseOffsets(nodeIndex)]);
end

maximumMarginalMismatch = verifyMatchedNodeMarginals( ...
    sourceSignalTemplates, numericalTolerance);
maximumClusterSyncMismatch = verifyClusterSynchronization( ...
    sourceSignalTemplates(:, :, clusterSyncSignalIndex), ...
    sourceClusterID, sourceClusterLabels);
assert(maximumClusterSyncMismatch < numericalTolerance, ...
    'The Step-14 cluster-sync source is not synchronized within clusters.');
signalDiagnosticTable = buildSignalDiagnosticTable( ...
    sourceSignalTemplates, sourceClusterID, signalLabels);
sourceSignalFingerprint = calculateSignalFingerprint( ...
    sourceSignalTemplates, snapshotIndices);
maximumSignalMagnitude = max(abs(sourceSignalTemplates(:)));
assert(max(etaValues) * maximumSignalMagnitude < 1, ...
    'The eta scan creates a nonpositive node-demand multiplier.');

%% 4. Allocate network-paired outputs
numberOfEtaValues = numel(etaValues);
resultSize = [numberOfTopologies, realizationsPerTopology, ...
    numberOfSignals, numberOfEtaValues, snapshotCount];
initialFailureCount = zeros(resultSize, 'uint16');
secondaryFailureCount = zeros(resultSize, 'uint16');
totalFailureCount = zeros(resultSize, 'uint16');
failureBatchCount = zeros(resultSize, 'uint8');
finalLargestComponentFraction = ones(resultSize);
finalServedDemandFraction = ones(resultSize);
networkInitialLoad = cell(numberOfTopologies, realizationsPerTopology);
networkCapacity = cell(numberOfTopologies, realizationsPerTopology);
maximumRoutingColumnSumError = zeros( ...
    numberOfTopologies, realizationsPerTopology);
maximumTargetSignalMultisetError = zeros( ...
    numberOfTopologies, realizationsPerTopology);
maximumFullSyncDemandError = zeros( ...
    numberOfTopologies, realizationsPerTopology);
checkpointWasReused = false(numberOfTopologies, realizationsPerTopology);

fprintf('\n');
fprintf('============================================================\n');
fprintf(' STEP 18: FIVE-SIGNAL-SOURCE ABLATION STARTED\n');
fprintf('============================================================\n');
fprintf('Signal sources                : 5\n');
fprintf('Target mapping                : Step17 HIGH response only\n');
fprintf('Target networks               : %d\n', ...
    numberOfTopologies * realizationsPerTopology);
fprintf('Nodes per network             : %d\n', numberOfNodes);
fprintf('Capacity margin, alpha        : %.2f\n', capacityMargin);
fprintf('Eta values                    : 0.10, 0.15, 0.20, 0.25, 0.30\n');
fprintf('Snapshots per signal/eta      : %d\n', snapshotCount);
fprintf('Source-to-group schedule      : all 4! permutations x 3\n');
fprintf('Disturbance during cascade    : frozen\n');
fprintf('Total OD before failure       : fixed\n');
fprintf('Inference unit                : target network\n');
fprintf('Full-sync role                : analytic negative control\n');
fprintf('LSCS/defense optimization     : NOT included\n');
fprintf('============================================================\n\n');

%% 5. Run or resume one complete checkpoint per target network
for topologyIndex = 1:numberOfTopologies
    for realizationIndex = 1:realizationsPerTopology
        adjacency = logical(networkAdjacency{ ...
            topologyIndex, realizationIndex});
        highTargetGroupID = double(getHighResponseAssignment( ...
            targetClusterAssignments, topologyIndex, realizationIndex, ...
            highResponseMappingIndex));
        highTargetGroupID = highTargetGroupID(:);
        validateTargetNetworkAndGroups(adjacency, highTargetGroupID, ...
            numberOfNodes, sourceClusterCount, targetGroupSize);

        checkpointFile = fullfile(checkpointDirectory, sprintf( ...
            'Step18_checkpoint_%s_%02d.mat', ...
            topologyLabels{topologyIndex}, realizationIndex));
        useCheckpoint = false;
        if isfile(checkpointFile)
            loadedCheckpoint = load(checkpointFile, 'checkpointData');
            if isfield(loadedCheckpoint, 'checkpointData')
                useCheckpoint = isCheckpointCompatible( ...
                    loadedCheckpoint.checkpointData, checkpointVersion, ...
                    adjacency, highTargetGroupID, etaValues, ...
                    snapshotIndices, snapshotClusterPermutation, ...
                    nodePhaseOffsets, sourceSignalFingerprint, ...
                    signalLabels, capacityMargin);
            end
        end

        if useCheckpoint
            networkResult = loadedCheckpoint.checkpointData.Result;
            checkpointWasReused(topologyIndex, realizationIndex) = true;
            progressTag = 'resumed';
        else
            networkResult = runOneTargetNetwork( ...
                adjacency, highTargetGroupID, sourceSignalTemplates, ...
                sourceClusterID, sourceClusterLabels, snapshotIndices, ...
                snapshotClusterPermutation, etaValues, capacityMargin, ...
                fullSyncSignalIndex, numericalTolerance);
            checkpointData = struct();
            checkpointData.Version = checkpointVersion;
            checkpointData.Created = char(datetime('now', ...
                'Format', 'yyyy-MM-dd HH:mm:ss'));
            checkpointData.Topology = topologyLabels{topologyIndex};
            checkpointData.Realization = realizationIndex;
            checkpointData.Adjacency = adjacency;
            checkpointData.HighTargetGroupID = highTargetGroupID;
            checkpointData.EtaValues = etaValues;
            checkpointData.SnapshotIndices = snapshotIndices;
            checkpointData.SnapshotClusterPermutation = ...
                snapshotClusterPermutation;
            checkpointData.NodePhaseOffsets = nodePhaseOffsets;
            checkpointData.SourceSignalFingerprint = ...
                sourceSignalFingerprint;
            checkpointData.SignalLabels = signalLabels;
            checkpointData.CapacityMargin = capacityMargin;
            checkpointData.Result = networkResult;
            save(checkpointFile, 'checkpointData', '-v7.3');
            progressTag = 'computed';
        end

        initialFailureCount(topologyIndex, realizationIndex, :, :, :) = ...
            reshape(networkResult.InitialFailureCount, ...
            [1, 1, numberOfSignals, numberOfEtaValues, snapshotCount]);
        secondaryFailureCount(topologyIndex, realizationIndex, :, :, :) = ...
            reshape(networkResult.SecondaryFailureCount, ...
            [1, 1, numberOfSignals, numberOfEtaValues, snapshotCount]);
        totalFailureCount(topologyIndex, realizationIndex, :, :, :) = ...
            reshape(networkResult.TotalFailureCount, ...
            [1, 1, numberOfSignals, numberOfEtaValues, snapshotCount]);
        failureBatchCount(topologyIndex, realizationIndex, :, :, :) = ...
            reshape(networkResult.FailureBatchCount, ...
            [1, 1, numberOfSignals, numberOfEtaValues, snapshotCount]);
        finalLargestComponentFraction( ...
            topologyIndex, realizationIndex, :, :, :) = reshape( ...
            networkResult.FinalLargestComponentFraction, ...
            [1, 1, numberOfSignals, numberOfEtaValues, snapshotCount]);
        finalServedDemandFraction( ...
            topologyIndex, realizationIndex, :, :, :) = reshape( ...
            networkResult.FinalServedDemandFraction, ...
            [1, 1, numberOfSignals, numberOfEtaValues, snapshotCount]);
        networkInitialLoad{topologyIndex, realizationIndex} = ...
            networkResult.InitialLoad;
        networkCapacity{topologyIndex, realizationIndex} = ...
            networkResult.Capacity;
        maximumRoutingColumnSumError(topologyIndex, realizationIndex) = ...
            networkResult.MaximumRoutingColumnSumError;
        maximumTargetSignalMultisetError(topologyIndex, realizationIndex) = ...
            networkResult.MaximumTargetSignalMultisetError;
        maximumFullSyncDemandError(topologyIndex, realizationIndex) = ...
            networkResult.MaximumFullSyncDemandError;

        [~, referenceEtaIndex] = min(abs(etaValues - referenceEta));
        referenceFinal = squeeze(mean(double( ...
            networkResult.TotalFailureCount(:, referenceEtaIndex, :)), ...
            3)) ./ numberOfNodes;
        fprintf(['%s %2d/%2d | %-8s | final@%.2f ', ...
            'R/M/I/F/C=%.3f/%.3f/%.3f/%.3f/%.3f\n'], ...
            topologyLabels{topologyIndex}, realizationIndex, ...
            realizationsPerTopology, progressTag, referenceEta, ...
            referenceFinal(1), referenceFinal(2), referenceFinal(3), ...
            referenceFinal(4), referenceFinal(5));
    end
end

assert(max(maximumRoutingColumnSumError, [], 'all') < 1.0e-8, ...
    'A routing influence column failed its path-length audit.');
assert(max(maximumTargetSignalMultisetError, [], 'all') < 1.0e-8, ...
    'Source-to-target mapping changed a snapshot signal multiset.');
assert(max(maximumFullSyncDemandError, [], 'all') < 1.0e-12, ...
    'The full-sync fixed-total OD negative control did not cancel.');
assert(all(initialFailureCount(:, :, fullSyncSignalIndex, :, :) == 0, ...
    'all'), 'Full-sync unexpectedly created an initial failure.');
assert(all(totalFailureCount(:, :, fullSyncSignalIndex, :, :) == 0, ...
    'all'), 'Full-sync unexpectedly created a cascade.');

%% 6. Network-level summaries and paired inference at eta = 0.20
networkMeanInitialFailedFraction = mean(double(initialFailureCount), 5) ...
    ./ numberOfNodes;
networkMeanFinalFailedFraction = mean(double(totalFailureCount), 5) ...
    ./ numberOfNodes;
networkMeanServedDemandFraction = mean( ...
    finalServedDemandFraction, 5);

summaryTable = buildSignalSummaryTable(topologyLabels, signalLabels, ...
    etaValues, networkMeanFinalFailedFraction, bootstrapRepeats, ...
    bootstrapSeed);
networkReferenceTable = buildNetworkReferenceTable( ...
    topologyLabels, signalLabels, etaValues, referenceEta, ...
    networkMeanInitialFailedFraction, networkMeanFinalFailedFraction, ...
    networkMeanServedDemandFraction);
contrastTable = buildClusterContrastTable( ...
    topologyLabels, signalLabels, etaValues, referenceEta, ...
    networkMeanFinalFailedFraction, clusterSyncSignalIndex, ...
    baselineSignalIndices, bootstrapRepeats, bootstrapSeed + 1000);
scenarioTable = buildScenarioTable(topologyLabels, signalLabels, ...
    etaValues, snapshotIndices, initialFailureCount, ...
    secondaryFailureCount, totalFailureCount, failureBatchCount, ...
    finalLargestComponentFraction, finalServedDemandFraction, ...
    numberOfNodes);

%% 7. Publication figure and machine-readable outputs
figureHandle = createStep18Figure(summaryTable, contrastTable, ...
    signalDiagnosticTable, topologyLabels, signalLabels, ...
    signalShortLabels, referenceEta);
figurePngFile = fullfile(outputDirectory, ...
    'Step18_five_signal_source_ablation_cascade.png');
figurePdfFile = fullfile(outputDirectory, ...
    'Step18_five_signal_source_ablation_cascade.pdf');
figureFigFile = fullfile(outputDirectory, ...
    'Step18_five_signal_source_ablation_cascade.fig');
exportgraphics(figureHandle, figurePngFile, 'Resolution', 600);
exportgraphics(figureHandle, figurePdfFile, 'ContentType', 'vector');
savefig(figureHandle, figureFigFile);
if ispc
    try
        exportgraphics(figureHandle, fullfile(outputDirectory, ...
            'Step18_five_signal_source_ablation_cascade.emf'), ...
            'ContentType', 'vector');
    catch exportError
        warning('Step18:EMFExport', 'EMF export skipped: %s', ...
            exportError.message);
    end
end

summaryCsvFile = fullfile(outputDirectory, ...
    'Step18_signal_summary_all_eta.csv');
networkCsvFile = fullfile(outputDirectory, ...
    'Step18_network_level_eta020.csv');
contrastCsvFile = fullfile(outputDirectory, ...
    'Step18_cluster_sync_contrasts_eta020.csv');
scenarioCsvFile = fullfile(outputDirectory, ...
    'Step18_complete_cascade_scenarios.csv');
diagnosticCsvFile = fullfile(outputDirectory, ...
    'Step18_signal_spatial_diagnostics.csv');
writetable(summaryTable, summaryCsvFile);
writetable(networkReferenceTable, networkCsvFile);
writetable(contrastTable, contrastCsvFile);
writetable(scenarioTable, scenarioCsvFile);
writetable(signalDiagnosticTable, diagnosticCsvFile);

analysisConfiguration = struct();
analysisConfiguration.Step14File = step14File;
analysisConfiguration.Step17File = step17File;
analysisConfiguration.CapacityMargin = capacityMargin;
analysisConfiguration.EtaValues = etaValues;
analysisConfiguration.ReferenceEta = referenceEta;
analysisConfiguration.SnapshotCount = snapshotCount;
analysisConfiguration.SignalLabels = signalLabels;
analysisConfiguration.HighResponseMappingIndex = ...
    highResponseMappingIndex;
analysisConfiguration.PhaseAssignmentSeed = phaseAssignmentSeed;
analysisConfiguration.BootstrapSeed = bootstrapSeed;
analysisConfiguration.BootstrapRepeats = bootstrapRepeats;
analysisConfiguration.InferenceUnit = 'target network';
analysisConfiguration.DemandCondition = 'fixed total before failure';
analysisConfiguration.DisturbanceCondition = 'frozen within cascade';
analysisConfiguration.FullSyncRole = ...
    ['analytic negative control; excluded from primary innovation ', ...
    'interpretation'];
analysisConfiguration.IncludesDefenseOptimization = false;
analysisConfiguration.IncludesLSCS = false;
analysisConfiguration.SignalLibraryCount = 1;
analysisConfiguration.ClaimBoundary = [ ...
    'Attack-side spatial-organization mechanism screen under HIGH-response ', ...
    'placement; not a defense-optimizer comparison or universal claim.'];

resultMatFile = fullfile(outputDirectory, ...
    'Step18_five_signal_source_ablation_cascade.mat');
save(resultMatFile, 'analysisConfiguration', 'signalLabels', ...
    'signalShortLabels', 'topologyLabels', 'etaValues', 'referenceEta', ...
    'snapshotIndices', 'snapshotClusterPermutation', ...
    'nodePhaseOffsets', 'sourceSignalFingerprint', 'sourceClusterID', ...
    'networkAdjacency', ...
    'targetClusterAssignments', 'networkInitialLoad', 'networkCapacity', ...
    'initialFailureCount', 'secondaryFailureCount', ...
    'totalFailureCount', 'failureBatchCount', ...
    'finalLargestComponentFraction', 'finalServedDemandFraction', ...
    'networkMeanInitialFailedFraction', ...
    'networkMeanFinalFailedFraction', ...
    'networkMeanServedDemandFraction', 'signalDiagnosticTable', ...
    'summaryTable', 'networkReferenceTable', 'contrastTable', ...
    'scenarioTable', 'maximumMarginalMismatch', ...
    'maximumClusterSyncMismatch', 'maximumRoutingColumnSumError', ...
    'maximumTargetSignalMultisetError', 'maximumFullSyncDemandError', ...
    'checkpointWasReused', '-v7.3');

fprintf('\n============================================================\n');
fprintf(' STEP 18 COMPLETED\n');
fprintf('============================================================\n');
fprintf('Complete cascade scenarios    : %d\n', ...
    numberOfTopologies * realizationsPerTopology * ...
    (numberOfSignals - 1) * numberOfEtaValues * snapshotCount);
fprintf('Analytic full-sync scenarios  : %d (verified, no rerouting needed)\n', ...
    numberOfTopologies * realizationsPerTopology * ...
    numberOfEtaValues * snapshotCount);
fprintf('Maximum marginal mismatch     : %.3e\n', ...
    maximumMarginalMismatch);
fprintf('Maximum full-sync OD error    : %.3e\n', ...
    max(maximumFullSyncDemandError, [], 'all'));
fprintf('MAT result                    : %s\n', resultMatFile);
fprintf('Contrast CSV                  : %s\n', contrastCsvFile);
fprintf('Figure PNG                    : %s\n', figurePngFile);
fprintf('\nNetwork-level paired contrasts at eta = %.2f:\n', referenceEta);
fprintf(['  Scope       | Baseline                  | mean diff | ', ...
    '95%% CI               | Holm p   | W/T/L\n']);
for contrastRowIndex = 1:height(contrastTable)
    fprintf(['  %-11s | %-25s | %+9.4f | [%+.4f,%+.4f] | ', ...
        '%.4g | %d/%d/%d\n'], ...
        contrastTable.Scope(contrastRowIndex), ...
        contrastTable.Baseline(contrastRowIndex), ...
        contrastTable.MeanClusterMinusBaseline(contrastRowIndex), ...
        contrastTable.CILower95(contrastRowIndex), ...
        contrastTable.CIUpper95(contrastRowIndex), ...
        contrastTable.HolmAdjustedP(contrastRowIndex), ...
        contrastTable.PositiveNetworkCount(contrastRowIndex), ...
        contrastTable.ZeroNetworkCount(contrastRowIndex), ...
        contrastTable.NegativeNetworkCount(contrastRowIndex));
end
fprintf(['Interpretation boundary       : full-sync is an analytic ', ...
    'negative control, not primary innovation evidence.\n']);

%% Local function: resolve the first available MAT input
function resolvedFile = resolveFirstExistingInput(candidateFiles, dialogTitle)
    for candidateIndex = 1:numel(candidateFiles)
        if isfile(candidateFiles{candidateIndex})
            resolvedFile = candidateFiles{candidateIndex};
            return;
        end
    end
    [selectedName, selectedPath] = uigetfile('*.mat', dialogTitle);
    assert(~isequal(selectedName, 0), ...
        'A required MAT-file selection was cancelled.');
    resolvedFile = fullfile(selectedPath, selectedName);
end

%% Local function: audit the 4! cycling schedule
function verifyPermutationSchedule(permutationSchedule, clusterCount)
    expectedPermutations = sortrows(perms(1:clusterCount));
    assert(all(sort(permutationSchedule, 2) == 1:clusterCount, 'all'), ...
        'A source-cluster permutation row is invalid.');
    uniqueSchedule = unique(permutationSchedule, 'rows');
    assert(isequal(sortrows(uniqueSchedule), expectedPermutations), ...
        'The schedule does not contain all 4! source-cluster permutations.');
    occurrenceCounts = zeros(size(expectedPermutations, 1), 1);
    for permutationIndex = 1:size(expectedPermutations, 1)
        occurrenceCounts(permutationIndex) = sum(all( ...
            permutationSchedule == expectedPermutations(permutationIndex, :), ...
            2));
    end
    assert(isscalar(unique(occurrenceCounts)), ...
        'The 4! source-cluster permutations are not equally represented.');
end

%% Local function: verify identical nodewise full-record marginals
function maximumMismatch = verifyMatchedNodeMarginals( ...
    signalTemplates, tolerance)
    [nodeCount, ~, signalCount] = size(signalTemplates);
    referenceMarginal = sort(signalTemplates(1, :, 1), 2);
    maximumMismatch = 0;
    for signalIndex = 1:signalCount
        for nodeIndex = 1:nodeCount
            currentMarginal = sort(signalTemplates(nodeIndex, :, ...
                signalIndex), 2);
            maximumMismatch = max(maximumMismatch, max(abs( ...
                currentMarginal - referenceMarginal)));
        end
    end
    assert(maximumMismatch < tolerance, ...
        ['The five sources do not share the same nodewise empirical ', ...
        'marginal over the full record.']);
end

%% Local function: verify exact synchronization within each source cluster
function maximumMismatch = verifyClusterSynchronization( ...
    clusterSignal, clusterID, clusterLabels)
    maximumMismatch = 0;
    for clusterIndex = 1:numel(clusterLabels)
        rows = clusterSignal(clusterID == clusterLabels(clusterIndex), :);
        clusterMean = mean(rows, 1);
        maximumMismatch = max(maximumMismatch, ...
            max(abs(rows - clusterMean), [], 'all'));
    end
end

%% Local function: full-record spatial-correlation diagnostics
function diagnosticTable = buildSignalDiagnosticTable( ...
    signalTemplates, clusterID, signalLabels)
    signalCount = numel(signalLabels);
    SignalSource = strings(signalCount, 1);
    MeanAbsoluteOffDiagonalCorrelation = zeros(signalCount, 1);
    MeanWithinClusterAbsoluteCorrelation = zeros(signalCount, 1);
    MeanBetweenClusterAbsoluteCorrelation = zeros(signalCount, 1);
    for signalIndex = 1:signalCount
        correlationMatrix = corrcoef(signalTemplates(:, :, signalIndex).');
        correlationMatrix(~isfinite(correlationMatrix)) = 0;
        nodeCount = size(correlationMatrix, 1);
        offDiagonalMask = ~eye(nodeCount);
        withinMask = clusterID == clusterID.' & offDiagonalMask;
        betweenMask = clusterID ~= clusterID.';
        SignalSource(signalIndex) = string(signalLabels{signalIndex});
        MeanAbsoluteOffDiagonalCorrelation(signalIndex) = mean( ...
            abs(correlationMatrix(offDiagonalMask)));
        MeanWithinClusterAbsoluteCorrelation(signalIndex) = mean( ...
            abs(correlationMatrix(withinMask)));
        MeanBetweenClusterAbsoluteCorrelation(signalIndex) = mean( ...
            abs(correlationMatrix(betweenMask)));
    end
    diagnosticTable = table(SignalSource, ...
        MeanAbsoluteOffDiagonalCorrelation, ...
        MeanWithinClusterAbsoluteCorrelation, ...
        MeanBetweenClusterAbsoluteCorrelation);
end

%% Local function: compact content fingerprint for checkpoint validity
function fingerprint = calculateSignalFingerprint(signalTemplates, ...
    snapshotIndices)
    sampledSignals = double(signalTemplates(:, snapshotIndices, :));
    [nodeCount, snapshotCount, signalCount] = size(sampledSignals);
    nodeWeights = reshape((1:nodeCount).', [nodeCount, 1, 1]);
    timeWeights = reshape(1:snapshotCount, [1, snapshotCount, 1]);
    signalWeights = reshape(1:signalCount, [1, 1, signalCount]);
    fingerprint = [sum(sampledSignals, 'all'); ...
        sum(sampledSignals .^ 2, 'all'); ...
        sum(sampledSignals .* nodeWeights, 'all'); ...
        sum(sampledSignals .* timeWeights, 'all'); ...
        sum(sampledSignals .* signalWeights, 'all'); ...
        sum(sampledSignals .* nodeWeights .* timeWeights .* ...
        signalWeights, 'all')];
end

%% Local function: support both Step17 3-D and Step17B 4-D cell arrays
function assignment = getHighResponseAssignment(assignments, ...
    topologyIndex, realizationIndex, mappingIndex)
    if ndims(assignments) >= 4
        assignment = assignments{topologyIndex, realizationIndex, ...
            mappingIndex, 1};
    else
        assignment = assignments{topologyIndex, realizationIndex, ...
            mappingIndex};
    end
    assert(~isempty(assignment), ...
        'The preregistered HIGH-response assignment is empty.');
end

%% Local function: validate one target network and balanced HIGH groups
function validateTargetNetworkAndGroups(adjacency, groupID, nodeCount, ...
    clusterCount, groupSize)
    assert(isequal(size(adjacency), [nodeCount, nodeCount]), ...
        'A target adjacency has an invalid size.');
    assert(isequal(adjacency, adjacency.') && ...
        ~any(diag(adjacency)) && any(adjacency, 'all'), ...
        'A target adjacency must be simple, undirected, and nonempty.');
    [~, componentCount] = connectedComponentLabels(adjacency);
    assert(componentCount == 1, 'A target network is disconnected.');
    assert(numel(groupID) == nodeCount && ...
        all(ismember(groupID, 1:clusterCount)), ...
        'A HIGH-response group vector has invalid labels.');
    groupCounts = accumarray(groupID, 1, [clusterCount, 1]);
    assert(all(groupCounts == groupSize), ...
        'A HIGH-response mapping is not exactly balanced.');
end

%% Local function: verify a reusable per-network checkpoint
function isCompatible = isCheckpointCompatible(checkpointData, version, ...
    adjacency, groupID, etaValues, snapshotIndices, ...
    snapshotPermutation, phaseOffsets, sourceFingerprint, signalLabels, ...
    capacityMargin)
    requiredFields = {'Version', 'Adjacency', 'HighTargetGroupID', ...
        'EtaValues', 'SnapshotIndices', 'SnapshotClusterPermutation', ...
        'NodePhaseOffsets', 'SourceSignalFingerprint', 'SignalLabels', ...
        'CapacityMargin', 'Result'};
    isCompatible = isstruct(checkpointData) && ...
        all(isfield(checkpointData, requiredFields));
    if ~isCompatible, return; end
    isCompatible = strcmp(checkpointData.Version, version) && ...
        isequal(logical(checkpointData.Adjacency), logical(adjacency)) && ...
        isequal(double(checkpointData.HighTargetGroupID(:)), ...
        double(groupID(:))) && ...
        isequal(double(checkpointData.EtaValues(:)), double(etaValues(:))) && ...
        isequal(double(checkpointData.SnapshotIndices(:)), ...
        double(snapshotIndices(:))) && ...
        isequal(double(checkpointData.SnapshotClusterPermutation), ...
        double(snapshotPermutation)) && ...
        isequal(double(checkpointData.NodePhaseOffsets(:)), ...
        double(phaseOffsets(:))) && ...
        max(abs(double(checkpointData.SourceSignalFingerprint(:)) - ...
        double(sourceFingerprint(:)))) < 1.0e-10 && ...
        isequal(cellstr(string(checkpointData.SignalLabels(:))), ...
        cellstr(string(signalLabels(:)))) && ...
        isequal(double(checkpointData.CapacityMargin), ...
        double(capacityMargin));
end

%% Local function: run all five signal sources on one target network
function result = runOneTargetNetwork(adjacency, targetGroupID, ...
    sourceSignalTemplates, sourceClusterID, sourceClusterLabels, ...
    snapshotIndices, snapshotPermutation, etaValues, capacityMargin, ...
    fullSyncSignalIndex, tolerance)

    nodeCount = size(adjacency, 1);
    signalCount = size(sourceSignalTemplates, 3);
    etaCount = numel(etaValues);
    currentSnapshotCount = numel(snapshotIndices);
    pairCount = nodeCount * (nodeCount - 1) ./ 2;
    [routingMatrix, pairSource, pairTarget, distanceMatrix, ~] = ...
        buildRoutingInfluenceMatrix(adjacency);
    initialLoad = sum(routingMatrix, 2);
    capacity = (1 + capacityMargin) .* initialLoad;
    capacityThreshold = capacity + tolerance .* max(capacity, 1);
    internalPositionCount = distanceMatrix(sub2ind( ...
        [nodeCount, nodeCount], pairSource, pairTarget)) - 1;
    maximumRoutingColumnSumError = max(abs( ...
        sum(routingMatrix, 1).' - internalPositionCount));

    targetSignals = mapSourceSignalsToTargetGroups( ...
        sourceSignalTemplates, sourceClusterID, sourceClusterLabels, ...
        targetGroupID, snapshotIndices, snapshotPermutation);
    maximumTargetSignalMultisetError = ...
        auditTargetSignalMultisets(targetSignals, sourceSignalTemplates, ...
        snapshotIndices);

    resultSize = [signalCount, etaCount, currentSnapshotCount];
    initialFailureCount = zeros(resultSize, 'uint16');
    secondaryFailureCount = zeros(resultSize, 'uint16');
    totalFailureCount = zeros(resultSize, 'uint16');
    failureBatchCount = zeros(resultSize, 'uint8');
    finalLargestComponentFraction = ones(resultSize);
    finalServedDemandFraction = ones(resultSize);
    forwardLinearIndex = sub2ind([nodeCount, nodeCount], ...
        pairSource, pairTarget);
    reverseLinearIndex = sub2ind([nodeCount, nodeCount], ...
        pairTarget, pairSource);
    maximumFullSyncDemandError = 0;

    for signalIndex = 1:signalCount
        for etaIndex = 1:etaCount
            eta = etaValues(etaIndex);
            for snapshotIndex = 1:currentSnapshotCount
                nodeSignal = targetSignals(:, snapshotIndex, signalIndex);
                nodeDemandMultiplier = 1 + eta .* nodeSignal;
                assert(all(nodeDemandMultiplier > 0), ...
                    'A node-demand multiplier became nonpositive.');
                demandPairVector = ...
                    nodeDemandMultiplier(pairSource) .* ...
                    nodeDemandMultiplier(pairTarget);
                demandPairVector = demandPairVector .* ...
                    (pairCount ./ sum(demandPairVector));
                assert(abs(sum(demandPairVector) - pairCount) < 1.0e-8, ...
                    'Fixed-total OD normalization failed.');

                if signalIndex == fullSyncSignalIndex
                    currentError = max(abs(demandPairVector - 1));
                    maximumFullSyncDemandError = max( ...
                        maximumFullSyncDemandError, currentError);
                    assert(currentError < 1.0e-12, ...
                        ['Fully synchronized chaos must cancel exactly ', ...
                        'under fixed-total OD normalization.']);
                    % Analytic negative control: no rerouting is required.
                    continue;
                end

                intactCurrentLoad = routingMatrix * demandPairVector;
                initialFailureMask = intactCurrentLoad > capacityThreshold;
                initialFailureCount(signalIndex, etaIndex, snapshotIndex) = ...
                    uint16(sum(initialFailureMask));
                if ~any(initialFailureMask)
                    continue;
                end

                demandMatrix = zeros(nodeCount);
                demandMatrix(forwardLinearIndex) = demandPairVector;
                demandMatrix(reverseLinearIndex) = demandPairVector;
                cascadeResult = runFrozenDemandCascade(adjacency, ...
                    demandMatrix, capacity, initialFailureMask, ...
                    pairCount, tolerance);
                secondaryFailureCount(signalIndex, etaIndex, snapshotIndex) = ...
                    uint16(cascadeResult.SecondaryFailureCount);
                totalFailureCount(signalIndex, etaIndex, snapshotIndex) = ...
                    uint16(cascadeResult.TotalFailureCount);
                failureBatchCount(signalIndex, etaIndex, snapshotIndex) = ...
                    uint8(cascadeResult.FailureBatchCount);
                finalLargestComponentFraction( ...
                    signalIndex, etaIndex, snapshotIndex) = ...
                    cascadeResult.FinalLargestComponentFraction;
                finalServedDemandFraction( ...
                    signalIndex, etaIndex, snapshotIndex) = ...
                    cascadeResult.FinalServedDemandFraction;
            end
        end
    end

    result = struct();
    result.InitialLoad = initialLoad;
    result.Capacity = capacity;
    result.InitialFailureCount = initialFailureCount;
    result.SecondaryFailureCount = secondaryFailureCount;
    result.TotalFailureCount = totalFailureCount;
    result.FailureBatchCount = failureBatchCount;
    result.FinalLargestComponentFraction = ...
        finalLargestComponentFraction;
    result.FinalServedDemandFraction = finalServedDemandFraction;
    result.MaximumRoutingColumnSumError = ...
        maximumRoutingColumnSumError;
    result.MaximumTargetSignalMultisetError = ...
        maximumTargetSignalMultisetError;
    result.MaximumFullSyncDemandError = maximumFullSyncDemandError;
end

%% Local function: apply the 24-permutation source-cluster schedule
function targetSignals = mapSourceSignalsToTargetGroups( ...
    sourceSignalTemplates, sourceClusterID, sourceClusterLabels, ...
    targetGroupID, snapshotIndices, snapshotPermutation)
    [nodeCount, ~, signalCount] = size(sourceSignalTemplates);
    snapshotCount = numel(snapshotIndices);
    clusterCount = numel(sourceClusterLabels);
    targetSignals = zeros(nodeCount, snapshotCount, signalCount);
    sourceNodeLists = cell(clusterCount, 1);
    targetNodeLists = cell(clusterCount, 1);
    for clusterIndex = 1:clusterCount
        sourceNodeLists{clusterIndex} = find(sourceClusterID == ...
            sourceClusterLabels(clusterIndex));
        targetNodeLists{clusterIndex} = find(targetGroupID == clusterIndex);
        assert(numel(sourceNodeLists{clusterIndex}) == ...
            numel(targetNodeLists{clusterIndex}), ...
            'Source-cluster and target-group sizes differ.');
    end
    for snapshotIndex = 1:snapshotCount
        sourceTimeIndex = snapshotIndices(snapshotIndex);
        for targetGroupIndex = 1:clusterCount
            sourceClusterIndex = snapshotPermutation( ...
                snapshotIndex, targetGroupIndex);
            sourceNodes = sourceNodeLists{sourceClusterIndex};
            targetNodes = targetNodeLists{targetGroupIndex};
            for signalIndex = 1:signalCount
                targetSignals(targetNodes, snapshotIndex, signalIndex) = ...
                    sourceSignalTemplates(sourceNodes, sourceTimeIndex, ...
                    signalIndex);
            end
        end
    end
end

%% Local function: mapping must preserve each source snapshot multiset
function maximumMismatch = auditTargetSignalMultisets( ...
    targetSignals, sourceSignalTemplates, snapshotIndices)
    snapshotCount = numel(snapshotIndices);
    signalCount = size(targetSignals, 3);
    maximumMismatch = 0;
    for signalIndex = 1:signalCount
        for snapshotIndex = 1:snapshotCount
            targetValues = sort(targetSignals(:, snapshotIndex, signalIndex));
            sourceValues = sort(sourceSignalTemplates(:, ...
                snapshotIndices(snapshotIndex), signalIndex));
            maximumMismatch = max(maximumMismatch, ...
                max(abs(targetValues - sourceValues)));
        end
    end
end

%% Local function: equal splitting among all unweighted shortest paths
function [routingMatrix, pairSource, pairTarget, ...
    distanceMatrix, pathCountMatrix] = ...
    buildRoutingInfluenceMatrix(adjacency)
    nodeCount = size(adjacency, 1);
    pairCount = nodeCount * (nodeCount - 1) ./ 2;
    pairSource = zeros(pairCount, 1);
    pairTarget = zeros(pairCount, 1);
    pairIndex = 0;
    for sourceNode = 1:(nodeCount - 1)
        for targetNode = (sourceNode + 1):nodeCount
            pairIndex = pairIndex + 1;
            pairSource(pairIndex) = sourceNode;
            pairTarget(pairIndex) = targetNode;
        end
    end
    neighborList = cell(nodeCount, 1);
    for nodeIndex = 1:nodeCount
        neighborList{nodeIndex} = find(adjacency(nodeIndex, :));
    end
    distanceMatrix = inf(nodeCount);
    pathCountMatrix = zeros(nodeCount);
    for sourceNode = 1:nodeCount
        distance = -ones(nodeCount, 1);
        pathCount = zeros(nodeCount, 1);
        distance(sourceNode) = 0;
        pathCount(sourceNode) = 1;
        queue = zeros(nodeCount, 1);
        queueHead = 1;
        queueTail = 1;
        queue(queueTail) = sourceNode;
        while queueHead <= queueTail
            currentNode = queue(queueHead);
            queueHead = queueHead + 1;
            currentNeighbors = neighborList{currentNode};
            for neighborIndex = 1:numel(currentNeighbors)
                nextNode = currentNeighbors(neighborIndex);
                if distance(nextNode) < 0
                    distance(nextNode) = distance(currentNode) + 1;
                    queueTail = queueTail + 1;
                    queue(queueTail) = nextNode;
                end
                if distance(nextNode) == distance(currentNode) + 1
                    pathCount(nextNode) = pathCount(nextNode) + ...
                        pathCount(currentNode);
                end
            end
        end
        distanceMatrix(sourceNode, :) = distance;
        pathCountMatrix(sourceNode, :) = pathCount;
    end
    routingMatrix = zeros(nodeCount, pairCount);
    for currentPairIndex = 1:numel(pairSource)
        sourceNode = pairSource(currentPairIndex);
        targetNode = pairTarget(currentPairIndex);
        shortestDistance = distanceMatrix(sourceNode, targetNode);
        totalShortestPaths = pathCountMatrix(sourceNode, targetNode);
        assert(isfinite(shortestDistance) && totalShortestPaths > 0, ...
            'A routed OD pair is disconnected.');
        for transitNode = 1:nodeCount
            if transitNode == sourceNode || transitNode == targetNode
                continue;
            end
            if distanceMatrix(sourceNode, transitNode) + ...
                    distanceMatrix(transitNode, targetNode) == ...
                    shortestDistance
                throughPathCount = ...
                    pathCountMatrix(sourceNode, transitNode) .* ...
                    pathCountMatrix(transitNode, targetNode);
                routingMatrix(transitNode, currentPairIndex) = ...
                    throughPathCount ./ totalShortestPaths;
            end
        end
    end
end

%% Local function: complete rerouting cascade under one frozen OD matrix
function result = runFrozenDemandCascade(adjacency, demandMatrix, ...
    capacity, initialFailureMask, originalTotalDemand, tolerance)
    nodeCount = numel(capacity);
    activeMask = true(nodeCount, 1);
    finalFailureMask = logical(initialFailureMask(:));
    activeMask(finalFailureMask) = false;
    secondaryCount = 0;
    secondaryRounds = 0;
    capacityThreshold = capacity + tolerance .* max(capacity, 1);
    while true
        activeNodeID = find(activeMask);
        if isempty(activeNodeID)
            currentLoad = zeros(nodeCount, 1);
            largestComponentSize = 0;
            servedDemand = 0;
        else
            [activeLoad, ~, largestComponentSize, servedDemand] = ...
                weightedTransitLoadAndService( ...
                adjacency(activeNodeID, activeNodeID), ...
                demandMatrix(activeNodeID, activeNodeID));
            currentLoad = zeros(nodeCount, 1);
            currentLoad(activeNodeID) = activeLoad;
        end
        newlyFailedMask = activeMask & ...
            (currentLoad > capacityThreshold);
        if ~any(newlyFailedMask), break; end
        secondaryRounds = secondaryRounds + 1;
        secondaryCount = secondaryCount + sum(newlyFailedMask);
        finalFailureMask(newlyFailedMask) = true;
        activeMask(newlyFailedMask) = false;
        assert(secondaryRounds <= nodeCount, ...
            'The cascade exceeded the maximum possible rounds.');
    end
    result = struct();
    result.SecondaryFailureCount = secondaryCount;
    result.TotalFailureCount = sum(finalFailureMask);
    result.FailureBatchCount = 1 + secondaryRounds;
    result.FinalLargestComponentFraction = ...
        largestComponentSize ./ nodeCount;
    result.FinalServedDemandFraction = ...
        servedDemand ./ originalTotalDemand;
end

%% Local function: weighted shortest-path transit load and served OD
function [nodeLoad, componentCount, largestComponentSize, ...
    servedDemand] = weightedTransitLoadAndService(adjacency, demandMatrix)
    nodeCount = size(adjacency, 1);
    nodeLoad = zeros(nodeCount, 1);
    if nodeCount == 0
        componentCount = 0;
        largestComponentSize = 0;
        servedDemand = 0;
        return;
    end
    neighborList = cell(nodeCount, 1);
    for nodeIndex = 1:nodeCount
        neighborList{nodeIndex} = find(adjacency(nodeIndex, :));
    end
    for sourceNode = 1:nodeCount
        predecessorList = cell(nodeCount, 1);
        shortestPathCount = zeros(nodeCount, 1);
        shortestPathCount(sourceNode) = 1;
        distance = -ones(nodeCount, 1);
        distance(sourceNode) = 0;
        queue = zeros(nodeCount, 1);
        stack = zeros(nodeCount, 1);
        queueHead = 1;
        queueTail = 1;
        stackSize = 0;
        queue(queueTail) = sourceNode;
        while queueHead <= queueTail
            currentNode = queue(queueHead);
            queueHead = queueHead + 1;
            stackSize = stackSize + 1;
            stack(stackSize) = currentNode;
            currentNeighbors = neighborList{currentNode};
            for neighborIndex = 1:numel(currentNeighbors)
                nextNode = currentNeighbors(neighborIndex);
                if distance(nextNode) < 0
                    distance(nextNode) = distance(currentNode) + 1;
                    queueTail = queueTail + 1;
                    queue(queueTail) = nextNode;
                end
                if distance(nextNode) == distance(currentNode) + 1
                    shortestPathCount(nextNode) = ...
                        shortestPathCount(nextNode) + ...
                        shortestPathCount(currentNode);
                    predecessorList{nextNode}(end + 1) = currentNode;
                end
            end
        end
        dependency = zeros(nodeCount, 1);
        targetDemand = demandMatrix(sourceNode, :).';
        while stackSize > 0
            downstreamNode = stack(stackSize);
            stackSize = stackSize - 1;
            predecessors = predecessorList{downstreamNode};
            for predecessorIndex = 1:numel(predecessors)
                upstreamNode = predecessors(predecessorIndex);
                dependency(upstreamNode) = dependency(upstreamNode) + ...
                    (shortestPathCount(upstreamNode) ./ ...
                    shortestPathCount(downstreamNode)) .* ...
                    (targetDemand(downstreamNode) + ...
                    dependency(downstreamNode));
            end
            if downstreamNode ~= sourceNode
                nodeLoad(downstreamNode) = nodeLoad(downstreamNode) + ...
                    dependency(downstreamNode);
            end
        end
    end
    nodeLoad = nodeLoad ./ 2;
    [componentLabels, componentCount, componentSizes] = ...
        connectedComponentLabels(adjacency);
    largestComponentSize = max(componentSizes);
    servedDemand = 0;
    for componentIndex = 1:componentCount
        componentNodes = find(componentLabels == componentIndex);
        componentDemand = triu( ...
            demandMatrix(componentNodes, componentNodes), 1);
        servedDemand = servedDemand + sum(componentDemand(:));
    end
end

%% Local function: connected components without optional toolboxes
function [labels, componentCount, componentSizes] = ...
    connectedComponentLabels(adjacency)
    nodeCount = size(adjacency, 1);
    labels = zeros(nodeCount, 1);
    componentCount = 0;
    componentSizes = zeros(nodeCount, 1);
    for startNode = 1:nodeCount
        if labels(startNode) ~= 0, continue; end
        componentCount = componentCount + 1;
        queue = zeros(nodeCount, 1);
        queueHead = 1;
        queueTail = 1;
        queue(queueTail) = startNode;
        labels(startNode) = componentCount;
        currentSize = 0;
        while queueHead <= queueTail
            currentNode = queue(queueHead);
            queueHead = queueHead + 1;
            currentSize = currentSize + 1;
            neighbors = find(adjacency(currentNode, :));
            for neighborIndex = 1:numel(neighbors)
                nextNode = neighbors(neighborIndex);
                if labels(nextNode) == 0
                    labels(nextNode) = componentCount;
                    queueTail = queueTail + 1;
                    queue(queueTail) = nextNode;
                end
            end
        end
        componentSizes(componentCount) = currentSize;
    end
    componentSizes = componentSizes(1:componentCount);
end

%% Local function: signal/eta summaries with network-level bootstrap CIs
function summaryTable = buildSignalSummaryTable(topologyLabels, ...
    signalLabels, etaValues, networkMeanFinal, bootstrapRepeats, randomSeed)
    topologyCount = numel(topologyLabels);
    realizationCount = size(networkMeanFinal, 2);
    signalCount = numel(signalLabels);
    etaCount = numel(etaValues);
    scopeLabels = [{'Overall'}; topologyLabels(:)];
    rowCount = numel(scopeLabels) * signalCount * etaCount;
    Scope = strings(rowCount, 1);
    SignalSource = strings(rowCount, 1);
    Eta = zeros(rowCount, 1);
    NetworkCount = zeros(rowCount, 1);
    MeanFinalFailedFraction = zeros(rowCount, 1);
    CILower95 = zeros(rowCount, 1);
    CIUpper95 = zeros(rowCount, 1);
    rowIndex = 0;
    for scopeIndex = 1:numel(scopeLabels)
        for signalIndex = 1:signalCount
            for etaIndex = 1:etaCount
                rowIndex = rowIndex + 1;
                if scopeIndex == 1
                    values = reshape(networkMeanFinal(:, :, ...
                        signalIndex, etaIndex), [], 1);
                    strata = repelem((1:topologyCount).', ...
                        realizationCount);
                else
                    values = reshape(networkMeanFinal(scopeIndex - 1, :, ...
                        signalIndex, etaIndex), [], 1);
                    strata = ones(numel(values), 1);
                end
                currentSeed = randomSeed + 10000 * scopeIndex + ...
                    100 * signalIndex + etaIndex;
                confidenceInterval = stratifiedBootstrapMeanCI(values, ...
                    strata, bootstrapRepeats, currentSeed);
                Scope(rowIndex) = string(scopeLabels{scopeIndex});
                SignalSource(rowIndex) = string(signalLabels{signalIndex});
                Eta(rowIndex) = etaValues(etaIndex);
                NetworkCount(rowIndex) = numel(values);
                MeanFinalFailedFraction(rowIndex) = mean(values);
                CILower95(rowIndex) = confidenceInterval(1);
                CIUpper95(rowIndex) = confidenceInterval(2);
            end
        end
    end
    summaryTable = table(Scope, SignalSource, Eta, NetworkCount, ...
        MeanFinalFailedFraction, CILower95, CIUpper95);
end

%% Local function: long network-level table at the reference eta
function networkTable = buildNetworkReferenceTable(topologyLabels, ...
    signalLabels, etaValues, referenceEta, networkMeanInitial, ...
    networkMeanFinal, networkMeanServed)
    [~, referenceEtaIndex] = min(abs(etaValues - referenceEta));
    assert(abs(etaValues(referenceEtaIndex) - referenceEta) < 1.0e-12, ...
        'The reference eta is absent from the scan.');
    topologyCount = numel(topologyLabels);
    realizationCount = size(networkMeanFinal, 2);
    signalCount = numel(signalLabels);
    rowCount = topologyCount * realizationCount * signalCount;
    Topology = strings(rowCount, 1);
    Realization = zeros(rowCount, 1);
    SignalSource = strings(rowCount, 1);
    Eta = repmat(referenceEta, rowCount, 1);
    MeanInitialFailedFraction = zeros(rowCount, 1);
    MeanFinalFailedFraction = zeros(rowCount, 1);
    MeanServedDemandFraction = zeros(rowCount, 1);
    rowIndex = 0;
    for topologyIndex = 1:topologyCount
        for realizationIndex = 1:realizationCount
            for signalIndex = 1:signalCount
                rowIndex = rowIndex + 1;
                Topology(rowIndex) = string(topologyLabels{topologyIndex});
                Realization(rowIndex) = realizationIndex;
                SignalSource(rowIndex) = string(signalLabels{signalIndex});
                MeanInitialFailedFraction(rowIndex) = networkMeanInitial( ...
                    topologyIndex, realizationIndex, signalIndex, ...
                    referenceEtaIndex);
                MeanFinalFailedFraction(rowIndex) = networkMeanFinal( ...
                    topologyIndex, realizationIndex, signalIndex, ...
                    referenceEtaIndex);
                MeanServedDemandFraction(rowIndex) = networkMeanServed( ...
                    topologyIndex, realizationIndex, signalIndex, ...
                    referenceEtaIndex);
            end
        end
    end
    networkTable = table(Topology, Realization, SignalSource, Eta, ...
        MeanInitialFailedFraction, MeanFinalFailedFraction, ...
        MeanServedDemandFraction);
end

%% Local function: Cluster-sync minus each baseline at eta = 0.20
function contrastTable = buildClusterContrastTable(topologyLabels, ...
    signalLabels, etaValues, referenceEta, networkMeanFinal, ...
    clusterSignalIndex, baselineIndices, bootstrapRepeats, randomSeed)
    [~, referenceEtaIndex] = min(abs(etaValues - referenceEta));
    topologyCount = numel(topologyLabels);
    realizationCount = size(networkMeanFinal, 2);
    scopeLabels = [{'Overall'}; topologyLabels(:)];
    contrastCount = numel(baselineIndices);
    rowCount = numel(scopeLabels) * contrastCount;
    Scope = strings(rowCount, 1);
    Baseline = strings(rowCount, 1);
    Contrast = strings(rowCount, 1);
    Eta = repmat(referenceEta, rowCount, 1);
    NetworkCount = zeros(rowCount, 1);
    MeanClusterMinusBaseline = zeros(rowCount, 1);
    CILower95 = zeros(rowCount, 1);
    CIUpper95 = zeros(rowCount, 1);
    ExactSignFlipP = zeros(rowCount, 1);
    HolmAdjustedP = zeros(rowCount, 1);
    PositiveNetworkCount = zeros(rowCount, 1);
    ZeroNetworkCount = zeros(rowCount, 1);
    NegativeNetworkCount = zeros(rowCount, 1);
    IsAnalyticNegativeControl = false(rowCount, 1);
    IsPrimaryInnovationEvidence = true(rowCount, 1);
    IsKeyCompetitiveContrast = false(rowCount, 1);
    rowIndex = 0;
    for scopeIndex = 1:numel(scopeLabels)
        currentRows = zeros(contrastCount, 1);
        for contrastIndex = 1:contrastCount
            rowIndex = rowIndex + 1;
            currentRows(contrastIndex) = rowIndex;
            baselineIndex = baselineIndices(contrastIndex);
            if scopeIndex == 1
                clusterValues = reshape(networkMeanFinal(:, :, ...
                    clusterSignalIndex, referenceEtaIndex), [], 1);
                baselineValues = reshape(networkMeanFinal(:, :, ...
                    baselineIndex, referenceEtaIndex), [], 1);
                strata = repelem((1:topologyCount).', ...
                    realizationCount);
            else
                clusterValues = reshape(networkMeanFinal( ...
                    scopeIndex - 1, :, clusterSignalIndex, ...
                    referenceEtaIndex), [], 1);
                baselineValues = reshape(networkMeanFinal( ...
                    scopeIndex - 1, :, baselineIndex, ...
                    referenceEtaIndex), [], 1);
                strata = ones(numel(clusterValues), 1);
            end
            pairedDifference = clusterValues - baselineValues;
            confidenceInterval = stratifiedBootstrapMeanCI( ...
                pairedDifference, strata, bootstrapRepeats, ...
                randomSeed + 10000 * scopeIndex + contrastIndex);
            Scope(rowIndex) = string(scopeLabels{scopeIndex});
            Baseline(rowIndex) = string(signalLabels{baselineIndex});
            Contrast(rowIndex) = "Cluster-sync chaos - " + ...
                string(signalLabels{baselineIndex});
            NetworkCount(rowIndex) = numel(pairedDifference);
            MeanClusterMinusBaseline(rowIndex) = mean(pairedDifference);
            CILower95(rowIndex) = confidenceInterval(1);
            CIUpper95(rowIndex) = confidenceInterval(2);
            ExactSignFlipP(rowIndex) = ...
                exactPairedSignFlipP(pairedDifference);
            PositiveNetworkCount(rowIndex) = sum(pairedDifference > 0);
            ZeroNetworkCount(rowIndex) = sum(pairedDifference == 0);
            NegativeNetworkCount(rowIndex) = sum(pairedDifference < 0);
            if baselineIndex == 3
                IsKeyCompetitiveContrast(rowIndex) = true;
            end
            if baselineIndex == 4
                IsAnalyticNegativeControl(rowIndex) = true;
                IsPrimaryInnovationEvidence(rowIndex) = false;
            end
        end
        HolmAdjustedP(currentRows) = holmAdjustedPValues( ...
            ExactSignFlipP(currentRows));
    end
    contrastTable = table(Scope, Baseline, Contrast, Eta, NetworkCount, ...
        MeanClusterMinusBaseline, CILower95, CIUpper95, ...
        ExactSignFlipP, HolmAdjustedP, PositiveNetworkCount, ...
        ZeroNetworkCount, NegativeNetworkCount, ...
        IsAnalyticNegativeControl, IsPrimaryInnovationEvidence, ...
        IsKeyCompetitiveContrast);
end

%% Local function: complete scenario table (snapshots are descriptive only)
function scenarioTable = buildScenarioTable(topologyLabels, signalLabels, ...
    etaValues, snapshotIndices, initialCount, secondaryCount, finalCount, ...
    batchCount, finalLCC, finalServed, nodeCount)
    topologyCount = numel(topologyLabels);
    realizationCount = size(finalCount, 2);
    signalCount = numel(signalLabels);
    etaCount = numel(etaValues);
    snapshotCount = numel(snapshotIndices);
    rowCount = topologyCount * realizationCount * signalCount * ...
        etaCount * snapshotCount;
    Topology = strings(rowCount, 1);
    Realization = zeros(rowCount, 1);
    SignalSource = strings(rowCount, 1);
    Eta = zeros(rowCount, 1);
    SnapshotRank = zeros(rowCount, 1);
    SourceTimeIndex = zeros(rowCount, 1);
    InitialFailureCount = zeros(rowCount, 1);
    SecondaryFailureCount = zeros(rowCount, 1);
    TotalFailureCount = zeros(rowCount, 1);
    FinalFailedFraction = zeros(rowCount, 1);
    FailureBatchCount = zeros(rowCount, 1);
    FinalLargestComponentFraction = zeros(rowCount, 1);
    FinalServedDemandFraction = zeros(rowCount, 1);
    rowIndex = 0;
    for topologyIndex = 1:topologyCount
        for realizationIndex = 1:realizationCount
            for signalIndex = 1:signalCount
                for etaIndex = 1:etaCount
                    for snapshotIndex = 1:snapshotCount
                        rowIndex = rowIndex + 1;
                        Topology(rowIndex) = ...
                            string(topologyLabels{topologyIndex});
                        Realization(rowIndex) = realizationIndex;
                        SignalSource(rowIndex) = ...
                            string(signalLabels{signalIndex});
                        Eta(rowIndex) = etaValues(etaIndex);
                        SnapshotRank(rowIndex) = snapshotIndex;
                        SourceTimeIndex(rowIndex) = ...
                            snapshotIndices(snapshotIndex);
                        InitialFailureCount(rowIndex) = double(initialCount( ...
                            topologyIndex, realizationIndex, signalIndex, ...
                            etaIndex, snapshotIndex));
                        SecondaryFailureCount(rowIndex) = ...
                            double(secondaryCount(topologyIndex, ...
                            realizationIndex, signalIndex, etaIndex, ...
                            snapshotIndex));
                        TotalFailureCount(rowIndex) = double(finalCount( ...
                            topologyIndex, realizationIndex, signalIndex, ...
                            etaIndex, snapshotIndex));
                        FinalFailedFraction(rowIndex) = ...
                            TotalFailureCount(rowIndex) ./ nodeCount;
                        FailureBatchCount(rowIndex) = double(batchCount( ...
                            topologyIndex, realizationIndex, signalIndex, ...
                            etaIndex, snapshotIndex));
                        FinalLargestComponentFraction(rowIndex) = finalLCC( ...
                            topologyIndex, realizationIndex, signalIndex, ...
                            etaIndex, snapshotIndex);
                        FinalServedDemandFraction(rowIndex) = finalServed( ...
                            topologyIndex, realizationIndex, signalIndex, ...
                            etaIndex, snapshotIndex);
                    end
                end
            end
        end
    end
    scenarioTable = table(Topology, Realization, SignalSource, Eta, ...
        SnapshotRank, SourceTimeIndex, InitialFailureCount, ...
        SecondaryFailureCount, TotalFailureCount, FinalFailedFraction, ...
        FailureBatchCount, FinalLargestComponentFraction, ...
        FinalServedDemandFraction);
end

%% Local function: topology-stratified nonparametric bootstrap of a mean
function confidenceInterval = stratifiedBootstrapMeanCI(values, strata, ...
    bootstrapRepeats, randomSeed)
    values = double(values(:));
    strata = double(strata(:));
    assert(numel(values) == numel(strata) && all(isfinite(values)), ...
        'Bootstrap inputs are invalid.');
    uniqueStrata = unique(strata, 'stable');
    savedRngState = rng;
    rng(randomSeed, 'twister');
    bootstrapMeans = zeros(bootstrapRepeats, 1);
    for repeatIndex = 1:bootstrapRepeats
        sampledValues = zeros(size(values));
        writeIndex = 0;
        for stratumIndex = 1:numel(uniqueStrata)
            currentValues = values(strata == uniqueStrata(stratumIndex));
            currentCount = numel(currentValues);
            sampledIndices = randi(currentCount, currentCount, 1);
            sampledValues(writeIndex + (1:currentCount)) = ...
                currentValues(sampledIndices);
            writeIndex = writeIndex + currentCount;
        end
        bootstrapMeans(repeatIndex) = mean(sampledValues);
    end
    rng(savedRngState);
    confidenceInterval = [simplePercentile(bootstrapMeans, 2.5), ...
        simplePercentile(bootstrapMeans, 97.5)];
end

%% Local function: exact two-sided paired sign-flip randomization test
function pValue = exactPairedSignFlipP(pairedDifferences)
    differences = double(pairedDifferences(:));
    differences = differences(isfinite(differences));
    sampleCount = numel(differences);
    assert(sampleCount >= 1 && sampleCount <= 40, ...
        'The exact sign-flip implementation supports 1--40 pairs.');
    observedAbsoluteSum = abs(sum(differences));
    comparisonTolerance = 1.0e-12 * max(1, sum(abs(differences)));
    if observedAbsoluteSum <= comparisonTolerance
        pValue = 1;
        return;
    end
    splitIndex = floor(sampleCount ./ 2);
    leftSums = enumerateSignedSums(differences(1:splitIndex));
    rightSums = sort(enumerateSignedSums( ...
        differences((splitIndex + 1):end)));
    effectiveThreshold = observedAbsoluteSum - comparisonTolerance;
    extremeCount = 0;
    for leftIndex = 1:numel(leftSums)
        leftValue = leftSums(leftIndex);
        lowerCut = -effectiveThreshold - leftValue;
        upperCut = effectiveThreshold - leftValue;
        countAtOrBelow = upperBoundCount(rightSums, lowerCut);
        firstAtOrAbove = lowerBoundIndex(rightSums, upperCut);
        countAtOrAbove = numel(rightSums) - firstAtOrAbove + 1;
        extremeCount = extremeCount + countAtOrBelow + countAtOrAbove;
    end
    pValue = min(1, extremeCount ./ (2 .^ sampleCount));
end

%% Local function: all signed sums for one meet-in-the-middle half
function signedSums = enumerateSignedSums(values)
    signedSums = 0;
    for valueIndex = 1:numel(values)
        currentValue = values(valueIndex);
        signedSums = [signedSums + currentValue; ...
            signedSums - currentValue];
    end
end

%% Local function: number of sorted values less than or equal to threshold
function count = upperBoundCount(sortedValues, threshold)
    low = 1;
    high = numel(sortedValues);
    count = 0;
    while low <= high
        middle = floor((low + high) ./ 2);
        if sortedValues(middle) <= threshold
            count = middle;
            low = middle + 1;
        else
            high = middle - 1;
        end
    end
end

%% Local function: first index of sorted value greater than/equal threshold
function index = lowerBoundIndex(sortedValues, threshold)
    low = 1;
    high = numel(sortedValues);
    index = numel(sortedValues) + 1;
    while low <= high
        middle = floor((low + high) ./ 2);
        if sortedValues(middle) >= threshold
            index = middle;
            high = middle - 1;
        else
            low = middle + 1;
        end
    end
end

%% Local function: Holm family-wise adjusted p-values
function adjustedP = holmAdjustedPValues(rawP)
    rawP = double(rawP(:));
    comparisonCount = numel(rawP);
    [sortedP, order] = sort(rawP, 'ascend');
    adjustedSorted = zeros(comparisonCount, 1);
    runningMaximum = 0;
    for rankIndex = 1:comparisonCount
        currentAdjusted = (comparisonCount - rankIndex + 1) .* ...
            sortedP(rankIndex);
        runningMaximum = max(runningMaximum, currentAdjusted);
        adjustedSorted(rankIndex) = min(1, runningMaximum);
    end
    adjustedP = zeros(comparisonCount, 1);
    adjustedP(order) = adjustedSorted;
end

%% Local function: toolbox-free linearly interpolated percentile
function percentileValue = simplePercentile(values, percentage)
    sortedValues = sort(double(values(:)));
    sampleCount = numel(sortedValues);
    assert(sampleCount >= 1, 'A percentile requires at least one value.');
    fractionalIndex = 1 + (sampleCount - 1) .* percentage ./ 100;
    lowerIndex = floor(fractionalIndex);
    upperIndex = ceil(fractionalIndex);
    interpolationWeight = fractionalIndex - lowerIndex;
    percentileValue = (1 - interpolationWeight) .* ...
        sortedValues(lowerIndex) + interpolationWeight .* ...
        sortedValues(upperIndex);
end

%% Local function: compact four-panel paper figure
function figureHandle = createStep18Figure(summaryTable, contrastTable, ...
    diagnosticTable, topologyLabels, signalLabels, shortLabels, ...
    referenceEta)
    signalCount = numel(signalLabels);
    colors = [ ...
        0.35, 0.35, 0.35; ...
        0.00, 0.45, 0.74; ...
        0.47, 0.67, 0.19; ...
        0.70, 0.70, 0.70; ...
        0.64, 0.08, 0.18];
    figureHandle = figure('Color', 'w', 'Position', [80, 80, 1320, 880]);
    layout = tiledlayout(figureHandle, 2, 2, ...
        'TileSpacing', 'compact', 'Padding', 'compact');

    axesA = nexttile(layout, 1);
    hold(axesA, 'on');
    for signalIndex = 1:signalCount
        rows = summaryTable.Scope == "Overall" & ...
            summaryTable.SignalSource == string(signalLabels{signalIndex});
        current = sortrows(summaryTable(rows, :), 'Eta');
        lowerError = current.MeanFinalFailedFraction - current.CILower95;
        upperError = current.CIUpper95 - current.MeanFinalFailedFraction;
        errorbar(axesA, current.Eta, current.MeanFinalFailedFraction, ...
            lowerError, upperError, '-o', 'Color', colors(signalIndex, :), ...
            'LineWidth', 1.5, 'MarkerFaceColor', colors(signalIndex, :), ...
            'MarkerSize', 5);
    end
    xline(axesA, referenceEta, ':k', '\eta=0.20', ...
        'LabelVerticalAlignment', 'bottom');
    xlabel(axesA, 'Disturbance strength, \eta');
    ylabel(axesA, 'Mean final failed fraction');
    title(axesA, '(a) Five-source ablation across all networks');
    legend(axesA, shortLabels, 'Location', 'northwest', ...
        'Box', 'off', 'FontSize', 8);
    grid(axesA, 'on');

    axesB = nexttile(layout, 2);
    topologyCount = numel(topologyLabels);
    barValues = zeros(topologyCount, signalCount);
    lowerErrors = zeros(size(barValues));
    upperErrors = zeros(size(barValues));
    for topologyIndex = 1:topologyCount
        for signalIndex = 1:signalCount
            row = summaryTable.Scope == string(topologyLabels{topologyIndex}) & ...
                summaryTable.SignalSource == string(signalLabels{signalIndex}) & ...
                abs(summaryTable.Eta - referenceEta) < 1.0e-12;
            barValues(topologyIndex, signalIndex) = ...
                summaryTable.MeanFinalFailedFraction(row);
            lowerErrors(topologyIndex, signalIndex) = ...
                barValues(topologyIndex, signalIndex) - ...
                summaryTable.CILower95(row);
            upperErrors(topologyIndex, signalIndex) = ...
                summaryTable.CIUpper95(row) - ...
                barValues(topologyIndex, signalIndex);
        end
    end
    barHandles = bar(axesB, barValues, 'grouped');
    hold(axesB, 'on');
    for signalIndex = 1:signalCount
        barHandles(signalIndex).FaceColor = colors(signalIndex, :);
        errorbar(axesB, barHandles(signalIndex).XEndPoints, ...
            barValues(:, signalIndex), lowerErrors(:, signalIndex), ...
            upperErrors(:, signalIndex), 'k.', 'LineWidth', 1);
    end
    set(axesB, 'XTickLabel', topologyLabels);
    ylabel(axesB, 'Mean final failed fraction');
    title(axesB, '(b) Topology-stratified effect at \eta=0.20');
    grid(axesB, 'on');

    axesC = nexttile(layout, 3);
    overallRows = contrastTable.Scope == "Overall";
    overallContrasts = contrastTable(overallRows, :);
    contrastMeans = overallContrasts.MeanClusterMinusBaseline;
    contrastLower = contrastMeans - overallContrasts.CILower95;
    contrastUpper = overallContrasts.CIUpper95 - contrastMeans;
    contrastColors = colors(1:4, :);
    contrastColors(4, :) = [0.75, 0.75, 0.75];
    contrastBars = bar(axesC, contrastMeans, 'FaceColor', 'flat');
    contrastBars.CData = contrastColors;
    hold(axesC, 'on');
    errorbar(axesC, 1:4, contrastMeans, contrastLower, contrastUpper, ...
        'k.', 'LineWidth', 1.2);
    yline(axesC, 0, '--k');
    set(axesC, 'XTick', 1:4, 'XTickLabel', ...
        {'Random', 'Single-mux', 'Independent', 'Full-sync NC'}, ...
        'XTickLabelRotation', 15);
    ylabel(axesC, 'Cluster-sync minus baseline');
    title(axesC, '(c) Paired network-level contrasts at \eta=0.20');
    grid(axesC, 'on');
    text(axesC, 4, contrastMeans(4), '  analytic NC', ...
        'VerticalAlignment', 'bottom', 'FontSize', 8);

    axesD = nexttile(layout, 4);
    diagnosticValues = [ ...
        diagnosticTable.MeanAbsoluteOffDiagonalCorrelation, ...
        diagnosticTable.MeanWithinClusterAbsoluteCorrelation, ...
        diagnosticTable.MeanBetweenClusterAbsoluteCorrelation];
    bar(axesD, diagnosticValues, 'grouped');
    set(axesD, 'XTickLabel', shortLabels, 'XTickLabelRotation', 18);
    ylabel(axesD, 'Mean absolute correlation');
    title(axesD, '(d) Signal spatial organization (full record)');
    legend(axesD, {'All off-diagonal', 'Within source cluster', ...
        'Between source clusters'}, 'Location', 'northwest', ...
        'Box', 'off', 'FontSize', 8);
    grid(axesD, 'on');

    allAxes = [axesA, axesB, axesC, axesD];
    set(allAxes, 'FontName', 'Arial', 'FontSize', 10, ...
        'LineWidth', 0.8, 'Box', 'on');
    title(layout, ['Step 18: matched-marginal signal-source ablation ', ...
        'under preregistered HIGH-response placement'], ...
        'FontName', 'Arial', 'FontSize', 13, 'FontWeight', 'bold');
end

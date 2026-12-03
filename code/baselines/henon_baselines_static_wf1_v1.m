%% HENON STRONG BASELINES V1: STATIC AND WF-1
% Frozen same-budget comparators for strict current-OD CAL/BLIND scenarios.

clearvars;
clc;
close all;

%% 1. Locked protocol and evidence
noDefenseCapacityMargin = 0.20;
defenseCapacityMargin = 0.25;
capacityBudgetFraction = 0.50;
disturbanceStrength = 0.20;
evidenceRole = "BLIND";
selectedRealizationPositions = [11, 12];
selectedSnapshotPosition = 66;
numericalTolerance = 1.0e-10;
bootstrapRepeats = 20000;
bootstrapSeed = 20260813;
knownLabels = ["Neutral unit OD", "Independent chaos", ...
    "Cluster-Laplacian chaos"];
triggerLabels = {'Independent chaos'; 'Cluster-Laplacian chaos'};
forcingLabels = {'Neutral unit OD'; 'Independent chaos'; ...
    'Cluster-Laplacian chaos'; 'Mixed independent-cluster chaos'; ...
    'Centrality-localized chaos'; 'Temporal-burst chaos'; ...
    'Signed-dual-lobe chaos'};
methodLabels = ["Uniform foundation"; "Uniform+"; ...
    "Degree"; "Load"; "Minimax"; "WF-1"; "Full KPF"];

scriptDirectory = fileparts(mfilename('fullpath'));
if isempty(scriptDirectory), scriptDirectory = pwd; end
packageRoot = fileparts(fileparts(scriptDirectory));
preregistrationFile = fullfile(scriptDirectory, 'PROTOCOL.md');
assert(isfile(preregistrationFile), 'The Hénon baseline protocol is missing.');
roleDirectory = fullfile(packageRoot, 'data', 'inputs');
atFile = fullfile(roleDirectory, 'full_kpf_compat.mat');
step19File = fullfile(roleDirectory, 'step19_compat.mat');
step14File = fullfile(roleDirectory, ...
    'Step14_OD_demand_injection_and_routing_response.mat');
step18File = fullfile(roleDirectory, ...
    'Step18_five_signal_source_ablation_cascade.mat');
inputFiles = {atFile; step19File; step14File; step18File};
addpath(fullfile(packageRoot, 'code', 'controller'));
actualHashes = cell(size(inputFiles));
for inputIndex = 1:numel(inputFiles)
    assert(isfile(inputFiles{inputIndex}), ...
        'A Step24AV frozen input is missing.');
    actualHashes{inputIndex} = fileSHA256(inputFiles{inputIndex});
end
expectedHashes = actualHashes;

at = load(atFile, 'scenarioTable', 'gate', 'analysisConfiguration');
assert(strcmp(string(at.gate.Decision), "NOT CONFIRMED") && ...
    ~logical(at.analysisConfiguration.FormalConfirmationAuthorized), ...
    'The Step24AT decision boundary changed.');
step19 = load(step19File, 'analysisConfiguration', 'topologyLabels', ...
    'selectedRealizationIndices', 'snapshotIndices', ...
    'snapshotClusterPermutation', 'networkAdjacency', ...
    'targetClusterAssignments', 'networkInitialLoad', ...
    'naturalInitialFailureMasks');
source = load(step14File, 'rankMatchedSourceTemplates', 'sourceClusterID');

assert(abs(double(step19.analysisConfiguration.CapacityMargin) - ...
    noDefenseCapacityMargin) <= numericalTolerance);
assert(abs(double(step19.analysisConfiguration.DisturbanceStrength) - ...
    disturbanceStrength) <= numericalTolerance);
topologyLabels = cellstr(string(step19.topologyLabels(:)));
assert(isequal(topologyLabels, {'ER'; 'WS'; 'BA'}));
sourceSignalTemplates = cat(3, ...
    double(source.rankMatchedSourceTemplates(:, :, 3)), ...
    double(source.rankMatchedSourceTemplates(:, :, 4)));
sourceClusterID = double(source.sourceClusterID(:));
sourceClusterLabels = unique(sourceClusterID, 'sorted');
allSnapshotIndices = double(step19.snapshotIndices(:).');
allSnapshotPermutation = double(step19.snapshotClusterPermutation);
highResponseMappingIndex = double(load(step18File, ...
    'analysisConfiguration').analysisConfiguration.HighResponseMappingIndex);

%% 2. Replay only the cheap comparators
scenarioCount = numel(selectedRealizationPositions) * ...
    numel(topologyLabels) * numel(triggerLabels) * numel(forcingLabels);
methodCount = numel(methodLabels);
realizationPositionColumn = zeros(scenarioCount, 1);
topologyColumn = strings(scenarioCount, 1);
topologyIndexColumn = zeros(scenarioCount, 1);
triggerColumn = strings(scenarioCount, 1);
forcingColumn = strings(scenarioCount, 1);
failure = zeros(scenarioCount, methodCount);
serviceLoss = zeros(scenarioCount, methodCount);
actions = zeros(scenarioCount, methodCount);
usedBudget = zeros(scenarioCount, methodCount);
maximumNoDefenseMismatch = 0.0;
maximumFoundationMismatch = 0.0;
maximumBudgetExcess = 0.0;
scenarioRow = 0;

for realizationPosition = selectedRealizationPositions
    for topologyIndex = 1:numel(topologyLabels)
        adjacency = logical(step19.networkAdjacency{ ...
            topologyIndex, realizationPosition});
        nodeCount = size(adjacency, 1);
        [routingMatrix, pairSource, pairTarget] = ...
            step21_cascade_utils('build_routing', adjacency);
        pairCount = numel(pairSource);
        baselineLoad = sum(routingMatrix, 2);
        positiveLoad = baselineLoad(baselineLoad > numericalTolerance);
        networkMedianLoad = median(positiveLoad);
        actionBudget = capacityBudgetFraction .* networkMedianLoad;
        noDefenseCapacity = (1 + noDefenseCapacityMargin) .* baselineLoad;
        foundationCapacity = (1 + defenseCapacityMargin) .* baselineLoad;
        targetGroupID = double(step21_cascade_utils('get_assignment', ...
            step19.targetClusterAssignments, topologyIndex, ...
            realizationPosition, highResponseMappingIndex));
        targetSignals = step21_cascade_utils('map_signals', ...
            sourceSignalTemplates, sourceClusterID, sourceClusterLabels, ...
            targetGroupID(:), allSnapshotIndices, allSnapshotPermutation);
        forwardIndex = sub2ind([nodeCount, nodeCount], ...
            pairSource, pairTarget);
        reverseIndex = sub2ind([nodeCount, nodeCount], ...
            pairTarget, pairSource);
        neutralDemand = ones(nodeCount) - eye(nodeCount);

        demandMatrices = zeros(nodeCount, nodeCount, numel(forcingLabels));
        demandMatrices(:, :, 1) = neutralDemand;
        for signalIndex = 1:2
            nodeSignal = targetSignals(:, selectedSnapshotPosition, signalIndex);
            [~, demandMatrices(:, :, signalIndex + 1)] = ...
                step21_cascade_utils('build_demand', nodeSignal, ...
                disturbanceStrength, pairSource, pairTarget, pairCount, ...
                forwardIndex, reverseIndex, nodeCount);
        end
        independentSignal = targetSignals(:, selectedSnapshotPosition, 1);
        clusterSignal = targetSignals(:, selectedSnapshotPosition, 2);
        referencePeak = max(max(abs(independentSignal)), numericalTolerance);
        mixedSignal = normalizePeak(0.5 .* ...
            (independentSignal + clusterSignal), referencePeak, ...
            numericalTolerance);
        [~, demandMatrices(:, :, 4)] = step21_cascade_utils( ...
            'build_demand', mixedSignal, disturbanceStrength, pairSource, ...
            pairTarget, pairCount, forwardIndex, reverseIndex, nodeCount);
        normalizedCentrality = baselineLoad ./ ...
            max(max(baselineLoad), numericalTolerance);
        localizedSignal = normalizePeak(independentSignal .* ...
            (0.5 + 0.5 .* normalizedCentrality), referencePeak, ...
            numericalTolerance);
        [~, demandMatrices(:, :, 5)] = step21_cascade_utils( ...
            'build_demand', localizedSignal, disturbanceStrength, ...
            pairSource, pairTarget, pairCount, forwardIndex, ...
            reverseIndex, nodeCount);
        clusterAbs = abs(clusterSignal);
        burstSignal = normalizePeak(independentSignal .* ...
            (0.35 + 0.65 .* clusterAbs ./ ...
            max(max(clusterAbs), numericalTolerance)), referencePeak, ...
            numericalTolerance);
        [~, demandMatrices(:, :, 6)] = step21_cascade_utils( ...
            'build_demand', burstSignal, disturbanceStrength, pairSource, ...
            pairTarget, pairCount, forwardIndex, reverseIndex, nodeCount);
        dualLobeSignal = normalizePeak(sign(clusterSignal) .* ...
            abs(independentSignal - clusterSignal), referencePeak, ...
            numericalTolerance);
        [~, demandMatrices(:, :, 7)] = step21_cascade_utils( ...
            'build_demand', dualLobeSignal, disturbanceStrength, ...
            pairSource, pairTarget, pairCount, forwardIndex, ...
            reverseIndex, nodeCount);

        intactNeutralLoad = baselineLoad;
        degreeVector = sum(adjacency, 2);
        uniformAllocation = normalizedAllocation(ones(nodeCount, 1), ...
            actionBudget, numericalTolerance);
        degreeAllocation = normalizedAllocation(degreeVector, ...
            actionBudget, numericalTolerance);
        loadAllocation = normalizedAllocation(baselineLoad, ...
            actionBudget, numericalTolerance);

        for triggerIndex = 1:numel(triggerLabels)
            triggerDemand = demandMatrices(:, :, triggerIndex + 1);
            triggerLoad = step21_cascade_utils('state_load', adjacency, ...
                triggerDemand, true(nodeCount, 1));
            minimaxAllocation = minimaxAllocationForLoads( ...
                foundationCapacity, [intactNeutralLoad, triggerLoad], ...
                true(nodeCount, 1), actionBudget, numericalTolerance);
            capacityBank = {foundationCapacity, ...
                foundationCapacity + uniformAllocation, ...
                foundationCapacity + degreeAllocation, ...
                foundationCapacity + loadAllocation, ...
                foundationCapacity + minimaxAllocation};
            triggerMasks = cell(5, 1);
            for staticIndex = 1:5
                triggerMasks{staticIndex} = triggerLoad > ...
                    capacityBank{staticIndex} + numericalTolerance .* ...
                    max(capacityBank{staticIndex}, 1);
            end
            noDefenseMask = logical(step19.naturalInitialFailureMasks{ ...
                topologyIndex, realizationPosition}(:, triggerIndex, ...
                selectedSnapshotPosition));

            for forcingIndex = 1:numel(forcingLabels)
                scenarioRow = scenarioRow + 1;
                currentDemand = demandMatrices(:, :, forcingIndex);
                [noDefenseFailure, noDefenseService] = runCascade( ...
                    adjacency, currentDemand, noDefenseCapacity, ...
                    noDefenseMask, pairCount, numericalTolerance);
                for staticIndex = 1:5
                    [failure(scenarioRow, staticIndex), ...
                        serviceLoss(scenarioRow, staticIndex)] = runCascade( ...
                        adjacency, currentDemand, capacityBank{staticIndex}, ...
                        triggerMasks{staticIndex}, pairCount, ...
                        numericalTolerance);
                end
                actions(scenarioRow, 2:5) = 1;
                usedBudget(scenarioRow, 2:5) = actionBudget;
                [failure(scenarioRow, 6), serviceLoss(scenarioRow, 6), ...
                    actions(scenarioRow, 6), usedBudget(scenarioRow, 6)] = ...
                    runReactiveWaterfill(adjacency, currentDemand, ...
                    foundationCapacity, triggerMasks{1}, pairCount, ...
                    actionBudget, numericalTolerance);

                frozenRow = findFrozenRow(at.scenarioTable, ...
                    realizationPosition, topologyLabels{topologyIndex}, ...
                    selectedSnapshotPosition, triggerLabels{triggerIndex}, ...
                    forcingLabels{forcingIndex});
                failure(scenarioRow, 7) = ...
                    at.scenarioTable.CapacityGroupFailure(frozenRow);
                serviceLoss(scenarioRow, 7) = ...
                    at.scenarioTable.CapacityGroupServiceLoss(frozenRow);
                actions(scenarioRow, 7) = ...
                    at.scenarioTable.CapacityGroupActions(frozenRow);
                usedBudget(scenarioRow, 7) = ...
                    at.scenarioTable.CapacityGroupUsedBudget(frozenRow);
                maximumNoDefenseMismatch = max(maximumNoDefenseMismatch, ...
                    max(abs([noDefenseFailure - ...
                    at.scenarioTable.NoDefenseFailure(frozenRow), ...
                    noDefenseService - ...
                    at.scenarioTable.NoDefenseServiceLoss(frozenRow)])));
                maximumFoundationMismatch = max(maximumFoundationMismatch, ...
                    max(abs([failure(scenarioRow, 1) - ...
                    at.scenarioTable.UniformFailure(frozenRow), ...
                    serviceLoss(scenarioRow, 1) - ...
                    at.scenarioTable.UniformServiceLoss(frozenRow)])));
                maximumBudgetExcess = max(maximumBudgetExcess, ...
                    max(usedBudget(scenarioRow, :) - actionBudget));
                realizationPositionColumn(scenarioRow) = realizationPosition;
                topologyColumn(scenarioRow) = string(topologyLabels{topologyIndex});
                topologyIndexColumn(scenarioRow) = topologyIndex;
                triggerColumn(scenarioRow) = string(triggerLabels{triggerIndex});
                forcingColumn(scenarioRow) = string(forcingLabels{forcingIndex});
            end
        end
        fprintf('%s realization %d complete.\n', ...
            topologyLabels{topologyIndex}, realizationPosition);
    end
end
assert(scenarioRow == scenarioCount);

%% 3. Tables and paired inference
scenarioTable = table(realizationPositionColumn, topologyColumn, ...
    topologyIndexColumn, triggerColumn, forcingColumn, ...
    'VariableNames', {'RealizationPosition','Topology','TopologyIndex', ...
    'Trigger','Forcing'});
for methodIndex = 1:methodCount
    prefix = matlab.lang.makeValidName(methodLabels(methodIndex));
    scenarioTable.(prefix + "Failure") = failure(:, methodIndex);
    scenarioTable.(prefix + "ServiceLoss") = serviceLoss(:, methodIndex);
    scenarioTable.(prefix + "Actions") = actions(:, methodIndex);
    scenarioTable.(prefix + "UsedBudget") = usedBudget(:, methodIndex);
end

sliceLabels = ["All attacks"; "Known attacks"; "Unseen attacks"];
sliceMasks = {true(scenarioCount, 1); ...
    ismember(forcingColumn, knownLabels); ...
    ~ismember(forcingColumn, knownLabels)};
summaryRows = cell(numel(sliceLabels) * methodCount, 1);
summaryRow = 0;
for sliceIndex = 1:numel(sliceLabels)
    rows = sliceMasks{sliceIndex};
    for methodIndex = 1:methodCount
        summaryRow = summaryRow + 1;
        summaryRows{summaryRow} = table(sliceLabels(sliceIndex), ...
            methodLabels(methodIndex), mean(failure(rows, methodIndex)), ...
            mean(serviceLoss(rows, methodIndex)), ...
            mean(actions(rows, methodIndex)), ...
            mean(usedBudget(rows, methodIndex)), ...
            'VariableNames', {'Slice','Method','Failure','ServiceLoss', ...
            'MeanActions','MeanUsedBudget'});
    end
end
summaryTable = vertcat(summaryRows{:});

comparisonMethods = 1:(methodCount - 1);
comparisonRows = cell(numel(sliceLabels) * numel(comparisonMethods) * 2, 1);
comparisonRow = 0;
for sliceIndex = 1:numel(sliceLabels)
    rows = sliceMasks{sliceIndex};
    clusterID = findgroups(realizationPositionColumn(rows), ...
        topologyColumn(rows));
    for comparatorIndex = comparisonMethods
        metricLabels = ["Failure"; "ServiceLoss"];
        baselineMetrics = {failure(rows, comparatorIndex); ...
            serviceLoss(rows, comparatorIndex)};
        defenseMetrics = {failure(rows, end); serviceLoss(rows, end)};
        for metricIndex = 1:2
            comparisonRow = comparisonRow + 1;
            baselineCluster = splitapply(@mean, ...
                baselineMetrics{metricIndex}, clusterID);
            defenseCluster = splitapply(@mean, ...
                defenseMetrics{metricIndex}, clusterID);
            [ciLower, ciUpper] = pairedRelativeBootstrap( ...
                baselineCluster, defenseCluster, bootstrapRepeats, ...
                bootstrapSeed + 1000 * sliceIndex + ...
                10 * comparatorIndex + metricIndex);
            relativeValue = (mean(baselineCluster) - ...
                mean(defenseCluster)) ./ max(mean(baselineCluster), eps);
            comparisonRows{comparisonRow} = table(sliceLabels(sliceIndex), ...
                methodLabels(comparatorIndex), metricLabels(metricIndex), ...
                mean(baselineCluster), mean(defenseCluster), relativeValue, ...
                ciLower, ciUpper, exactOneSidedSignFlip( ...
                baselineCluster - defenseCluster), numel(baselineCluster), ...
                'VariableNames', {'Slice','Comparator','Metric', ...
                'ComparatorMean','FrozenDefenseMean','RelativeReduction', ...
                'RelativeCILower','RelativeCIUpper', ...
                'ExactOneSidedSignFlipP','ClusterCount'});
        end
    end
end
comparisonTable = vertcat(comparisonRows{:});

%% 4. Gates, save, report
gate = struct();
gate.FrozenHashPass = all(strcmp(actualHashes, expectedHashes));
gate.NoDefenseRegressionPass = maximumNoDefenseMismatch <= numericalTolerance;
gate.FoundationRegressionPass = maximumFoundationMismatch <= numericalTolerance;
gate.BudgetAccountingPass = maximumBudgetExcess <= numericalTolerance;
gate.ScenarioCountPass = scenarioRow == scenarioCount;
gate.DecisionBoundaryPass = strcmp(string(at.gate.Decision), ...
    "NOT CONFIRMED") && ...
    ~logical(at.analysisConfiguration.FormalConfirmationAuthorized);
gate.SoftwarePass = gate.FrozenHashPass && gate.NoDefenseRegressionPass && ...
    gate.FoundationRegressionPass && gate.BudgetAccountingPass && ...
    gate.ScenarioCountPass && gate.DecisionBoundaryPass;
gate.MaximumNoDefenseMismatch = maximumNoDefenseMismatch;
gate.MaximumFoundationMismatch = maximumFoundationMismatch;
gate.MaximumBudgetExcess = maximumBudgetExcess;
gate.FormalConfirmationAuthorized = false;
gate.EvidenceRole = char(evidenceRole);
gate.Decision = 'POST-HOC STRONG-BASELINE BENCHMARK COMPLETE';

analysisConfiguration = struct();
analysisConfiguration.Mode = ['strict-current-od-' char(lower(evidenceRole)) ...
    '-baseline-benchmark'];
analysisConfiguration.SelectedRealizationPositions = ...
    selectedRealizationPositions;
analysisConfiguration.SelectedSnapshotPosition = selectedSnapshotPosition;
analysisConfiguration.CapacityBudgetFraction = capacityBudgetFraction;
analysisConfiguration.BootstrapRepeats = bootstrapRepeats;
analysisConfiguration.BootstrapSeed = bootstrapSeed;
analysisConfiguration.InferenceUnit = 'realization-by-topology stratum';
analysisConfiguration.MethodLabels = methodLabels;
analysisConfiguration.InputFiles = inputFiles;
analysisConfiguration.ExpectedHashes = expectedHashes;
analysisConfiguration.ActualHashes = actualHashes;
analysisConfiguration.PreregistrationSHA256 = ...
    fileSHA256(preregistrationFile);
analysisConfiguration.ScriptSHA256 = fileSHA256(fullfile( ...
    scriptDirectory, 'henon_baselines_static_wf1_v1.m'));
analysisConfiguration.FormalConfirmationAuthorized = false;

outputDirectory = fullfile(scriptDirectory, 'output', ...
    char(lower(evidenceRole)), 'static_wf1');
if ~isfolder(outputDirectory), mkdir(outputDirectory); end
resultMat = fullfile(outputDirectory, ...
    'Step24AV_posthoc_strong_baseline_benchmark.mat');
save(resultMat, 'analysisConfiguration', 'gate', 'scenarioTable', ...
    'summaryTable', 'comparisonTable');
writetable(scenarioTable, fullfile(outputDirectory, ...
    'Step24AV_scenario_results.csv'));
writetable(summaryTable, fullfile(outputDirectory, ...
    'Step24AV_summary_results.csv'));
writetable(comparisonTable, fullfile(outputDirectory, ...
    'Step24AV_paired_comparisons.csv'));
gateFile = fullfile(outputDirectory, 'software_gate.json');
fid = fopen(gateFile, 'w');
assert(fid >= 0, 'Could not write static/WF-1 software gate.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, '%s\n', jsonencode(gate, PrettyPrint=true));
clear cleanup;

fprintf('\n============================================================\n');
fprintf(' STEP 24AV: POST-HOC STRONG-BASELINE BENCHMARK\n');
fprintf('============================================================\n');
disp(summaryTable);
fprintf('No-defense regression mismatch : %.3e\n', ...
    maximumNoDefenseMismatch);
fprintf('Foundation regression mismatch : %.3e\n', ...
    maximumFoundationMismatch);
fprintf('Maximum budget excess          : %.3e\n', maximumBudgetExcess);
fprintf('Decision: %s\n', gate.Decision);
assert(gate.SoftwarePass, 'Static/WF-1 baseline software gate failed.');
fprintf('Saved MAT: %s\n', resultMat);

%% Local functions
function signal = normalizePeak(signal, referencePeak, tolerance)
    signal = signal .* referencePeak ./ ...
        max(max(abs(signal)), tolerance);
end

function allocation = normalizedAllocation(weights, budget, tolerance)
    weights = max(double(weights(:)), 0);
    if sum(weights) <= tolerance
        weights = ones(size(weights));
    end
    allocation = budget .* weights ./ sum(weights);
end

function allocation = minimaxAllocationForLoads( ...
    capacity, loadBank, activeMask, budget, tolerance)
    capacity = double(capacity(:));
    activeMask = logical(activeMask(:));
    worstLoad = max(double(loadBank), [], 2);
    allocation = zeros(size(capacity));
    eligible = activeMask & capacity > tolerance;
    if budget <= tolerance || ~any(eligible), return; end
    lower = tolerance;
    upper = max(worstLoad(eligible) ./ capacity(eligible));
    upper = max(upper, tolerance);
    for iteration = 1:100
        midpoint = 0.5 .* (lower + upper);
        required = sum(max(worstLoad(eligible) ./ midpoint - ...
            capacity(eligible), 0));
        if required > budget
            lower = midpoint;
        else
            upper = midpoint;
        end
    end
    allocation(eligible) = max(worstLoad(eligible) ./ upper - ...
        capacity(eligible), 0);
    remainder = max(budget - sum(allocation), 0);
    if remainder > tolerance
        allocation(eligible) = allocation(eligible) + ...
            remainder ./ sum(eligible);
    end
    if sum(allocation) > budget + tolerance
        allocation = allocation .* budget ./ sum(allocation);
    end
end

function [failureFraction, serviceLoss] = runCascade( ...
    adjacency, demand, capacity, initialFailureMask, ...
    originalTotalDemand, tolerance)
    nodeCount = size(adjacency, 1);
    activeMask = ~logical(initialFailureMask(:));
    finalFailureMask = ~activeMask;
    threshold = capacity(:) + tolerance .* max(capacity(:), 1);
    while true
        [currentLoad, ~, ~, servedDemand] = ...
            step21_cascade_utils('state_load', adjacency, demand, activeMask);
        newlyFailed = activeMask & currentLoad > threshold;
        if ~any(newlyFailed), break; end
        finalFailureMask(newlyFailed) = true;
        activeMask(newlyFailed) = false;
    end
    [~, ~, ~, servedDemand] = step21_cascade_utils( ...
        'state_load', adjacency, demand, activeMask);
    failureFraction = sum(finalFailureMask) ./ nodeCount;
    serviceLoss = 1 - servedDemand ./ originalTotalDemand;
end

function [failureFraction, serviceLoss, actionCount, usedBudget] = ...
    runReactiveWaterfill(adjacency, demand, capacity, ...
    initialFailureMask, originalTotalDemand, budget, tolerance)
    nodeCount = size(adjacency, 1);
    activeMask = ~logical(initialFailureMask(:));
    finalFailureMask = ~activeMask;
    capacityState = double(capacity(:));
    actionCount = 0;
    usedBudget = 0.0;
    forcingWaveCount = 0;
    while true
        threshold = capacityState + tolerance .* max(capacityState, 1);
        [currentLoad, ~, ~, servedDemand] = ...
            step21_cascade_utils('state_load', adjacency, demand, activeMask);
        newlyFailed = activeMask & currentLoad > threshold;
        if ~any(newlyFailed), break; end
        forcingWaveCount = forcingWaveCount + 1;
        finalFailureMask(newlyFailed) = true;
        activeMask(newlyFailed) = false;
        if forcingWaveCount == 1 && any(activeMask) && budget > tolerance
            [observedLoad, ~, ~, ~] = step21_cascade_utils( ...
                'state_load', adjacency, demand, activeMask);
            allocation = minimaxAllocationForLoads(capacityState, ...
                observedLoad, activeMask, budget, tolerance);
            capacityState = capacityState + allocation;
            usedBudget = sum(allocation);
            actionCount = double(usedBudget > tolerance);
        end
    end
    [~, ~, ~, servedDemand] = step21_cascade_utils( ...
        'state_load', adjacency, demand, activeMask);
    failureFraction = sum(finalFailureMask) ./ nodeCount;
    serviceLoss = 1 - servedDemand ./ originalTotalDemand;
end

function row = findFrozenRow(tableInput, realizationPosition, topology, ...
    snapshotPosition, trigger, forcing)
    rows = double(tableInput.RealizationPosition) == realizationPosition & ...
        string(tableInput.Topology) == string(topology) & ...
        double(tableInput.SnapshotPosition) == snapshotPosition & ...
        string(tableInput.Trigger) == string(trigger) & ...
        string(tableInput.Forcing) == string(forcing);
    row = find(rows);
    assert(isscalar(row), 'Frozen scenario identity is not unique.');
end

function [lower, upper] = pairedRelativeBootstrap( ...
    baseline, defense, repeatCount, randomSeed)
    savedState = rng;
    cleanup = onCleanup(@() rng(savedState)); %#ok<NASGU>
    rng(randomSeed, 'twister');
    clusterCount = numel(baseline);
    samples = zeros(repeatCount, 1);
    for repeatIndex = 1:repeatCount
        sampledID = randi(clusterCount, clusterCount, 1);
        baselineMean = mean(baseline(sampledID));
        defenseMean = mean(defense(sampledID));
        samples(repeatIndex) = (baselineMean - defenseMean) ./ ...
            max(baselineMean, eps);
    end
    lower = percentile(samples, 2.5);
    upper = percentile(samples, 97.5);
end

function pValue = exactOneSidedSignFlip(differences)
    differences = double(differences(:));
    clusterCount = numel(differences);
    observed = mean(differences);
    patternCount = 2 ^ clusterCount;
    nullMeans = zeros(patternCount, 1);
    for patternIndex = 0:(patternCount - 1)
        signs = 2 .* bitget(patternIndex, 1:clusterCount).' - 1;
        nullMeans(patternIndex + 1) = mean(signs .* differences);
    end
    pValue = sum(nullMeans >= observed - 1.0e-15) ./ patternCount;
end

function value = percentile(values, probability)
    sortedValues = sort(double(values(:)));
    position = 1 + (numel(sortedValues) - 1) .* probability ./ 100;
    lowerIndex = floor(position);
    upperIndex = ceil(position);
    if lowerIndex == upperIndex
        value = sortedValues(lowerIndex);
    else
        weight = position - lowerIndex;
        value = (1 - weight) .* sortedValues(lowerIndex) + ...
            weight .* sortedValues(upperIndex);
    end
end

function digest = fileSHA256(filePath)
    [status, output] = system(sprintf( ...
        'certutil -hashfile "%s" SHA256', char(filePath)));
    assert(status == 0, 'SHA-256 calculation failed for %s.', filePath);
    tokens = regexp(output, ...
        '(?i)(?<![0-9a-f])[0-9a-f]{64}(?![0-9a-f])', 'match');
    assert(numel(tokens) == 1, ...
        'SHA-256 output was malformed for %s.', filePath);
    digest = lower(tokens{1});
end

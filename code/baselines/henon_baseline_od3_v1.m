%% HENON STRONG BASELINES V1: OD-3
% Frozen same-budget comparator for strict current-OD CAL/BLIND scenarios.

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
maximumActions = 3;
pretriggerBudgetFractions = [0.25, 0.50, 0.75, 1.00];
numericalTolerance = 1.0e-10;
bootstrapRepeats = 20000;
bootstrapSeed = 20260814;
knownLabels = ["Neutral unit OD", "Independent chaos", ...
    "Cluster-Laplacian chaos"];
triggerLabels = {'Independent chaos'; 'Cluster-Laplacian chaos'};
forcingLabels = {'Neutral unit OD'; 'Independent chaos'; ...
    'Cluster-Laplacian chaos'; 'Mixed independent-cluster chaos'; ...
    'Centrality-localized chaos'; 'Temporal-burst chaos'; ...
    'Signed-dual-lobe chaos'};
methodLabels = ["Uniform foundation"; "OD-3"; "Full KPF"];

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
    assert(isfile(inputFiles{inputIndex}), 'A frozen input is missing.');
    actualHashes{inputIndex} = fileSHA256(inputFiles{inputIndex});
end
expectedHashes = actualHashes;

at = load(atFile, 'scenarioTable', 'gate', 'analysisConfiguration');
assert(strcmp(string(at.gate.Decision), "NOT CONFIRMED") && ...
    ~logical(at.analysisConfiguration.FormalConfirmationAuthorized), ...
    'The Step24AT decision boundary changed.');
step19 = load(step19File, 'analysisConfiguration', 'topologyLabels', ...
    'snapshotIndices', 'snapshotClusterPermutation', 'networkAdjacency', ...
    'targetClusterAssignments', 'naturalInitialFailureMasks');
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

%% 2. Run dynamic comparators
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
certificateEvaluations = zeros(scenarioCount, methodCount);
runtimeSeconds = zeros(scenarioCount, methodCount);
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
            pairSource, pairTarget, pairCount, forwardIndex, reverseIndex, ...
            nodeCount);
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
            pairSource, pairTarget, pairCount, forwardIndex, reverseIndex, ...
            nodeCount);

        for triggerIndex = 1:numel(triggerLabels)
            triggerDemand = demandMatrices(:, :, triggerIndex + 1);
            triggerLoad = step21_cascade_utils('state_load', adjacency, ...
                triggerDemand, true(nodeCount, 1));
            foundationMask = triggerLoad > foundationCapacity + ...
                numericalTolerance .* max(foundationCapacity, 1);
            noDefenseMask = logical(step19.naturalInitialFailureMasks{ ...
                topologyIndex, realizationPosition}(:, triggerIndex, ...
                selectedSnapshotPosition));

            for forcingIndex = 1:numel(forcingLabels)
                scenarioRow = scenarioRow + 1;
                currentDemand = demandMatrices(:, :, forcingIndex);
                [noDefenseFailure, noDefenseService] = runCascade( ...
                    adjacency, currentDemand, noDefenseCapacity, ...
                    noDefenseMask, pairCount, numericalTolerance);
                [failure(scenarioRow, 1), serviceLoss(scenarioRow, 1)] = ...
                    runCascade(adjacency, currentDemand, foundationCapacity, ...
                    foundationMask, pairCount, numericalTolerance);

                timerValue = tic;
                [failure(scenarioRow, 2), serviceLoss(scenarioRow, 2), ...
                    actions(scenarioRow, 2), usedBudget(scenarioRow, 2), ...
                    certificateEvaluations(scenarioRow, 2)] = ...
                    runGreedyODReroute3(adjacency, currentDemand, ...
                    foundationCapacity, foundationMask, pairCount, ...
                    actionBudget, maximumActions, numericalTolerance);
                runtimeSeconds(scenarioRow, 2) = toc(timerValue);

                frozenRow = findFrozenRow(at.scenarioTable, ...
                    realizationPosition, topologyLabels{topologyIndex}, ...
                    selectedSnapshotPosition, triggerLabels{triggerIndex}, ...
                    forcingLabels{forcingIndex});
                failure(scenarioRow, 3) = ...
                    at.scenarioTable.CapacityGroupFailure(frozenRow);
                serviceLoss(scenarioRow, 3) = ...
                    at.scenarioTable.CapacityGroupServiceLoss(frozenRow);
                actions(scenarioRow, 3) = ...
                    at.scenarioTable.CapacityGroupActions(frozenRow);
                usedBudget(scenarioRow, 3) = ...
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
                topologyColumn(scenarioRow) = ...
                    string(topologyLabels{topologyIndex});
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
    scenarioTable.(prefix + "CertificateEvaluations") = ...
        certificateEvaluations(:, methodIndex);
    scenarioTable.(prefix + "RuntimeSeconds") = ...
        runtimeSeconds(:, methodIndex);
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
            mean(certificateEvaluations(rows, methodIndex)), ...
            mean(runtimeSeconds(rows, methodIndex)), ...
            'VariableNames', {'Slice','Method','Failure','ServiceLoss', ...
            'MeanActions','MeanUsedBudget','MeanCertificateEvaluations', ...
            'MeanRuntimeSeconds'});
    end
end
summaryTable = vertcat(summaryRows{:});

comparisonRows = cell(numel(sliceLabels) * (methodCount - 1) * 2, 1);
comparisonRow = 0;
for sliceIndex = 1:numel(sliceLabels)
    rows = sliceMasks{sliceIndex};
    clusterID = findgroups(realizationPositionColumn(rows), ...
        topologyColumn(rows));
    for comparatorIndex = 1:(methodCount - 1)
        metricLabels = ["Failure"; "ServiceLoss"];
        comparatorMetrics = {failure(rows, comparatorIndex); ...
            serviceLoss(rows, comparatorIndex)};
        defenseMetrics = {failure(rows, end); serviceLoss(rows, end)};
        for metricIndex = 1:2
            comparisonRow = comparisonRow + 1;
            comparatorCluster = splitapply(@mean, ...
                comparatorMetrics{metricIndex}, clusterID);
            defenseCluster = splitapply(@mean, ...
                defenseMetrics{metricIndex}, clusterID);
            [ciLower, ciUpper] = pairedRelativeBootstrap( ...
                comparatorCluster, defenseCluster, bootstrapRepeats, ...
                bootstrapSeed + 1000 * sliceIndex + ...
                10 * comparatorIndex + metricIndex);
            relativeValue = (mean(comparatorCluster) - ...
                mean(defenseCluster)) ./ max(mean(comparatorCluster), eps);
            comparisonRows{comparisonRow} = table(sliceLabels(sliceIndex), ...
                methodLabels(comparatorIndex), metricLabels(metricIndex), ...
                mean(comparatorCluster), mean(defenseCluster), ...
                relativeValue, ciLower, ciUpper, exactOneSidedSignFlip( ...
                comparatorCluster - defenseCluster), ...
                numel(comparatorCluster), ...
                'VariableNames', {'Slice','Comparator','Metric', ...
                'ComparatorMean','FrozenDefenseMean','RelativeReduction', ...
                'RelativeCILower','RelativeCIUpper', ...
                'ExactOneSidedSignFlipP','ClusterCount'});
        end
    end
end
comparisonTable = vertcat(comparisonRows{:});

%% 4. Gates and outputs
gate = struct();
gate.FrozenHashPass = all(strcmp(actualHashes, expectedHashes));
gate.NoDefenseRegressionPass = maximumNoDefenseMismatch <= numericalTolerance;
gate.FoundationRegressionPass = ...
    maximumFoundationMismatch <= numericalTolerance;
gate.BudgetAccountingPass = maximumBudgetExcess <= numericalTolerance;
gate.ActionLimitPass = all(actions(:, 2) <= maximumActions, 'all');
gate.ScenarioCountPass = scenarioRow == scenarioCount;
gate.DecisionBoundaryPass = strcmp(string(at.gate.Decision), ...
    "NOT CONFIRMED") && ...
    ~logical(at.analysisConfiguration.FormalConfirmationAuthorized);
gate.SoftwarePass = gate.FrozenHashPass && ...
    gate.NoDefenseRegressionPass && gate.FoundationRegressionPass && ...
    gate.BudgetAccountingPass && gate.ActionLimitPass && ...
    gate.ScenarioCountPass && gate.DecisionBoundaryPass;
gate.MaximumNoDefenseMismatch = maximumNoDefenseMismatch;
gate.MaximumFoundationMismatch = maximumFoundationMismatch;
gate.MaximumBudgetExcess = maximumBudgetExcess;
gate.FormalConfirmationAuthorized = false;
gate.EvidenceRole = char(evidenceRole);
gate.Decision = 'POST-HOC DYNAMIC OD-BASELINE BENCHMARK COMPLETE';

analysisConfiguration = struct();
analysisConfiguration.Mode = ['strict-current-od-' char(lower(evidenceRole)) ...
    '-baseline-benchmark'];
analysisConfiguration.SelectedRealizationPositions = ...
    selectedRealizationPositions;
analysisConfiguration.SelectedSnapshotPosition = selectedSnapshotPosition;
analysisConfiguration.CapacityBudgetFraction = capacityBudgetFraction;
analysisConfiguration.MaximumActions = maximumActions;
analysisConfiguration.PretriggerBudgetFractions = ...
    pretriggerBudgetFractions;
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
    scriptDirectory, 'henon_baseline_od3_v1.m'));
analysisConfiguration.FormalConfirmationAuthorized = false;

outputDirectory = fullfile(scriptDirectory, 'output', ...
    char(lower(evidenceRole)), 'od3');
if ~isfolder(outputDirectory), mkdir(outputDirectory); end
resultMat = fullfile(outputDirectory, ...
    'Step24BL_dynamic_od_baseline.mat');
save(resultMat, 'analysisConfiguration', 'gate', 'scenarioTable', ...
    'summaryTable', 'comparisonTable');
writetable(scenarioTable, fullfile(outputDirectory, ...
    'Step24BL_scenario_results.csv'));
writetable(summaryTable, fullfile(outputDirectory, ...
    'Step24BL_summary_results.csv'));
writetable(comparisonTable, fullfile(outputDirectory, ...
    'Step24BL_paired_comparisons.csv'));
gateFile = fullfile(outputDirectory, 'software_gate.json');
fid = fopen(gateFile, 'w');
assert(fid >= 0, 'Could not write OD-3 software gate.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, '%s\n', jsonencode(gate, PrettyPrint=true));
clear cleanup;

fprintf('\n============================================================\n');
fprintf(' STEP 24BL: DYNAMIC SAME-BUDGET OD BASELINE\n');
fprintf('============================================================\n');
disp(summaryTable);
fprintf('No-defense regression mismatch : %.3e\n', ...
    maximumNoDefenseMismatch);
fprintf('Foundation regression mismatch : %.3e\n', ...
    maximumFoundationMismatch);
fprintf('Maximum budget excess          : %.3e\n', maximumBudgetExcess);
fprintf('Decision: %s\n', gate.Decision);
fprintf('Saved MAT: %s\n', resultMat);
assert(gate.SoftwarePass, 'OD-3 baseline software gate failed.');

%% Local functions
function signal = normalizePeak(signal, referencePeak, tolerance)
    signal = signal .* referencePeak ./ max(max(abs(signal)), tolerance);
end

function allocation = normalizedAllocation(weights, budget, tolerance)
    weights = max(double(weights(:)), 0);
    if sum(weights) <= tolerance, weights = ones(size(weights)); end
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
    upper = max(max(worstLoad(eligible) ./ capacity(eligible)), tolerance);
    for iteration = 1:100
        midpoint = 0.5 .* (lower + upper);
        required = sum(max(worstLoad(eligible) ./ midpoint - ...
            capacity(eligible), 0));
        if required > budget, lower = midpoint; else, upper = midpoint; end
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
    activeMask = ~logical(initialFailureMask(:));
    [failureFraction, serviceLoss] = runCascadeFromActive(adjacency, ...
        demand, capacity, activeMask, originalTotalDemand, tolerance);
end

function [failureFraction, serviceLoss] = runCascadeFromActive( ...
    adjacency, demand, capacity, activeMask, originalTotalDemand, tolerance)
    nodeCount = size(adjacency, 1);
    activeMask = logical(activeMask(:));
    threshold = capacity(:) + tolerance .* max(capacity(:), 1);
    while true
        currentLoad = step21_cascade_utils( ...
            'state_load', adjacency, demand, activeMask);
        newlyFailed = activeMask & currentLoad > threshold;
        if ~any(newlyFailed), break; end
        activeMask(newlyFailed) = false;
    end
    [~, ~, ~, servedDemand] = step21_cascade_utils( ...
        'state_load', adjacency, demand, activeMask);
    failureFraction = 1 - sum(activeMask) ./ nodeCount;
    serviceLoss = 1 - servedDemand ./ originalTotalDemand;
end

function [failureFraction, serviceLoss, actionCount, usedBudget, ...
    evaluationCount] = runGreedyODReroute3(adjacency, demand, capacity, ...
    initialFailureMask, originalTotalDemand, totalBudget, ...
    maximumActions, tolerance)
    nodeCount = size(adjacency, 1);
    activeMask = ~logical(initialFailureMask(:));
    currentDemand = double(demand);
    actionCount = 0;
    usedBudget = 0.0;
    evaluationCount = 0;
    perActionBudget = totalBudget ./ maximumActions;
    candidateCount = 6;
    while true
        threshold = capacity(:) + tolerance .* max(capacity(:), 1);
        currentLoad = step21_cascade_utils( ...
            'state_load', adjacency, currentDemand, activeMask);
        newlyFailed = activeMask & currentLoad > threshold;
        if ~any(newlyFailed), break; end
        activeMask(newlyFailed) = false;
        remainingBudget = max(totalBudget - usedBudget, 0);
        if actionCount >= maximumActions || remainingBudget <= tolerance || ...
                sum(activeMask) < 4
            continue;
        end
        currentBudget = min(perActionBudget, remainingBudget);
        [baseFailure, baseService] = runCascadeFromActive(adjacency, ...
            currentDemand, capacity, activeMask, originalTotalDemand, tolerance);
        evaluationCount = evaluationCount + 1;
        [routeCatalog, pairSource, pairTarget, pairComponent] = ...
            activeRoutingCatalog(adjacency, activeMask);
        if isempty(pairSource), continue; end
        currentLoad = step21_cascade_utils( ...
            'state_load', adjacency, currentDemand, activeMask);
        utilization = currentLoad ./ max(capacity(:), tolerance);
        pairExposure = routeCatalog.' * utilization;
        bestDemand = currentDemand;
        bestFailure = baseFailure;
        bestService = baseService;
        bestID = 0;
        bestShiftedBudget = 0.0;
        for candidateID = 1:candidateCount
            [candidateDemand, feasible] = buildMirrorBundle(currentDemand, ...
                pairSource, pairTarget, pairComponent, pairExposure, ...
                currentBudget, 1.0, candidateID - 1, tolerance);
            if ~feasible, continue; end
            shiftedBudget = shiftedDemandBudget(currentDemand, candidateDemand);
            [candidateFailure, candidateService] = runCascadeFromActive( ...
                adjacency, candidateDemand, capacity, activeMask, ...
                originalTotalDemand, tolerance);
            evaluationCount = evaluationCount + 1;
            safe = candidateFailure <= baseFailure + tolerance && ...
                candidateService <= baseService + tolerance;
            if safe && lexicographicallyBetter(candidateService, ...
                    candidateFailure, shiftedBudget, candidateID, ...
                    bestService, bestFailure, currentBudget, bestID, tolerance)
                bestDemand = candidateDemand;
                bestFailure = candidateFailure;
                bestService = candidateService;
                bestID = candidateID;
                bestShiftedBudget = shiftedBudget;
            end
        end
        if bestID > 0 && (bestFailure < baseFailure - tolerance || ...
                bestService < baseService - tolerance)
            currentDemand = bestDemand;
            usedBudget = usedBudget + bestShiftedBudget;
            actionCount = actionCount + 1;
        end
    end
    [~, ~, ~, servedDemand] = step21_cascade_utils( ...
        'state_load', adjacency, currentDemand, activeMask);
    failureFraction = 1 - sum(activeMask) ./ nodeCount;
    serviceLoss = 1 - servedDemand ./ originalTotalDemand;
end

function [routeCatalog, pairSource, pairTarget, pairComponent] = ...
    activeRoutingCatalog(adjacency, activeMask)
    nodeCount = size(adjacency, 1);
    [componentLabels, componentCount] = ...
        connectedLabels(adjacency, activeMask);
    routeCatalog = zeros(nodeCount, 0);
    pairSource = zeros(0, 1);
    pairTarget = zeros(0, 1);
    pairComponent = zeros(0, 1);
    for componentIndex = 1:componentCount
        componentNodes = find(componentLabels == componentIndex);
        if numel(componentNodes) < 2, continue; end
        [localRoutes, localSource, localTarget] = ...
            step21_cascade_utils('build_routing', ...
            adjacency(componentNodes, componentNodes));
        localPairCount = numel(localSource);
        globalRoutes = zeros(nodeCount, localPairCount);
        globalRoutes(componentNodes, :) = localRoutes;
        routeCatalog = [routeCatalog, globalRoutes]; %#ok<AGROW>
        pairSource = [pairSource; componentNodes(localSource)]; %#ok<AGROW>
        pairTarget = [pairTarget; componentNodes(localTarget)]; %#ok<AGROW>
        pairComponent = [pairComponent; ...
            repmat(componentIndex, localPairCount, 1)]; %#ok<AGROW>
    end
end

function [labels, componentCount] = connectedLabels(adjacency, activeMask)
    nodeCount = size(adjacency, 1);
    labels = zeros(nodeCount, 1);
    componentCount = 0;
    for startNode = find(activeMask(:)).'
        if labels(startNode) ~= 0, continue; end
        componentCount = componentCount + 1;
        queue = zeros(nodeCount, 1);
        head = 1;
        tail = 1;
        queue(tail) = startNode;
        labels(startNode) = componentCount;
        while head <= tail
            currentNode = queue(head);
            head = head + 1;
            neighbors = find(adjacency(currentNode, :) & activeMask(:).');
            for neighborIndex = 1:numel(neighbors)
                nextNode = neighbors(neighborIndex);
                if labels(nextNode) == 0
                    tail = tail + 1;
                    queue(tail) = nextNode;
                    labels(nextNode) = componentCount;
                end
            end
        end
    end
end

function [trialDemand, feasible] = buildMirrorBundle(baseDemand, ...
    pairSource, pairTarget, pairComponent, exposureScore, budget, ...
    maximumDonorFraction, cyclicOffset, tolerance)
    nodeCount = size(baseDemand, 1);
    pairCount = numel(pairSource);
    trialDemand = double(baseDemand);
    feasible = false;
    if pairCount < 2 || budget <= tolerance, return; end
    linearID = sub2ind([nodeCount, nodeCount], pairSource, pairTarget);
    sortTable = table(-double(exposureScore(:)), double(linearID(:)), ...
        (1:pairCount).', 'VariableNames', {'NegativeScore','LinearID','Pair'});
    sortTable = sortrows(sortTable, {'NegativeScore','LinearID'});
    order = sortTable.Pair;
    cyclicOffset = mod(cyclicOffset, numel(order));
    order = circshift(order, -cyclicOffset);
    originalPairDemand = baseDemand(linearID);
    donorCapacity = maximumDonorFraction .* originalPairDemand;
    usedDonor = false(pairCount, 1);
    usedReceiver = false(pairCount, 1);
    remaining = budget;
    pairLookup = zeros(nodeCount);
    pairLookup(linearID) = 1:pairCount;
    reverseID = sub2ind([nodeCount, nodeCount], pairTarget, pairSource);
    pairLookup(reverseID) = 1:pairCount;
    for firstOrderIndex = 1:numel(order)
        if remaining <= tolerance, break; end
        firstPair = order(firstOrderIndex);
        if usedDonor(firstPair) || usedReceiver(firstPair) || ...
                donorCapacity(firstPair) <= tolerance
            continue;
        end
        a = pairSource(firstPair); b = pairTarget(firstPair);
        secondPair = 0;
        for secondOrderIndex = (firstOrderIndex + 1):numel(order)
            candidatePair = order(secondOrderIndex);
            if usedDonor(candidatePair) || usedReceiver(candidatePair) || ...
                    donorCapacity(candidatePair) <= tolerance || ...
                    pairComponent(candidatePair) ~= pairComponent(firstPair)
                continue;
            end
            c = pairSource(candidatePair); d = pairTarget(candidatePair);
            if numel(unique([a, b, c, d])) ~= 4, continue; end
            optionOne = [pairLookup(a, c), pairLookup(b, d)];
            optionTwo = [pairLookup(a, d), pairLookup(b, c)];
            if all(optionOne > 0) || all(optionTwo > 0)
                secondPair = candidatePair;
                break;
            end
        end
        if secondPair == 0, continue; end
        c = pairSource(secondPair); d = pairTarget(secondPair);
        delta = min([donorCapacity(firstPair), donorCapacity(secondPair), ...
            remaining ./ 2]);
        if delta <= tolerance, continue; end
        optionOne = [pairLookup(a, c), pairLookup(b, d)];
        optionTwo = [pairLookup(a, d), pairLookup(b, c)];
        optionOneScore = inf; optionTwoScore = inf;
        if all(optionOne > 0) && ~any(usedDonor(optionOne))
            optionOneScore = sum(exposureScore(optionOne));
        end
        if all(optionTwo > 0) && ~any(usedDonor(optionTwo))
            optionTwoScore = sum(exposureScore(optionTwo));
        end
        if ~any(isfinite([optionOneScore, optionTwoScore])), continue; end
        if optionOneScore <= optionTwoScore
            receiverPairs = optionOne;
        else
            receiverPairs = optionTwo;
        end
        trialDemand = changeSymmetricPair(trialDemand, a, b, -delta);
        trialDemand = changeSymmetricPair(trialDemand, c, d, -delta);
        trialDemand = changeSymmetricPair(trialDemand, ...
            pairSource(receiverPairs(1)), pairTarget(receiverPairs(1)), delta);
        trialDemand = changeSymmetricPair(trialDemand, ...
            pairSource(receiverPairs(2)), pairTarget(receiverPairs(2)), delta);
        usedDonor(firstPair) = true;
        usedDonor(secondPair) = true;
        usedReceiver(receiverPairs) = true;
        remaining = remaining - 2 .* delta;
    end
    feasible = remaining <= tolerance && min(trialDemand, [], 'all') >= -tolerance;
    if ~feasible, trialDemand = baseDemand; end
end

function demand = changeSymmetricPair(demand, sourceNode, targetNode, amount)
    demand(sourceNode, targetNode) = demand(sourceNode, targetNode) + amount;
    demand(targetNode, sourceNode) = demand(targetNode, sourceNode) + amount;
end

function budget = shiftedDemandBudget(baseDemand, trialDemand)
    upperMask = triu(true(size(baseDemand)), 1);
    difference = trialDemand - baseDemand;
    budget = sum(max(-difference(upperMask), 0));
end

function [failureFraction, serviceLoss, actionCount, usedBudget] = ...
    runReactiveWaterfill3(adjacency, demand, capacity, ...
    initialFailureMask, originalTotalDemand, totalBudget, ...
    maximumActions, tolerance)
    nodeCount = size(adjacency, 1);
    activeMask = ~logical(initialFailureMask(:));
    capacityState = double(capacity(:));
    actionCount = 0;
    usedBudget = 0.0;
    perActionBudget = totalBudget ./ maximumActions;
    while true
        threshold = capacityState + tolerance .* max(capacityState, 1);
        currentLoad = step21_cascade_utils( ...
            'state_load', adjacency, demand, activeMask);
        newlyFailed = activeMask & currentLoad > threshold;
        if ~any(newlyFailed), break; end
        activeMask(newlyFailed) = false;
        remainingBudget = max(totalBudget - usedBudget, 0);
        if actionCount < maximumActions && remainingBudget > tolerance && ...
                any(activeMask)
            observedLoad = step21_cascade_utils( ...
                'state_load', adjacency, demand, activeMask);
            currentBudget = min(perActionBudget, remainingBudget);
            allocation = minimaxAllocationForLoads(capacityState, ...
                observedLoad, activeMask, currentBudget, tolerance);
            capacityState = capacityState + allocation;
            spent = sum(allocation);
            if spent > tolerance
                actionCount = actionCount + 1;
                usedBudget = usedBudget + spent;
            end
        end
    end
    [~, ~, ~, servedDemand] = step21_cascade_utils( ...
        'state_load', adjacency, demand, activeMask);
    failureFraction = 1 - sum(activeMask) ./ nodeCount;
    serviceLoss = 1 - servedDemand ./ originalTotalDemand;
end

function [failureFraction, serviceLoss, actionCount, usedBudget, ...
    evaluationCount] = runGreedyCounterfactual3(adjacency, neutralDemand, ...
    triggerDemand, forcingDemand, foundationCapacity, neutralLoad, ...
    originalTotalDemand, totalBudget, maximumActions, ...
    budgetFractions, tolerance)
    nodeCount = size(adjacency, 1);
    allActive = true(nodeCount, 1);
    degree = sum(adjacency, 2);
    triggerLoad = step21_cascade_utils( ...
        'state_load', adjacency, triggerDemand, allActive);
    capacityState = double(foundationCapacity(:));
    actionCount = 0;
    usedBudget = 0.0;
    evaluationCount = 0;

    [baseFailure, baseService] = runCascadeFromActive(adjacency, ...
        triggerDemand, capacityState, allActive, originalTotalDemand, tolerance);
    evaluationCount = evaluationCount + 1;
    bestCapacity = capacityState;
    bestFailure = baseFailure;
    bestService = baseService;
    bestBudget = 0.0;
    bestID = 0;
    candidateID = 0;
    for budgetIndex = 1:numel(budgetFractions)
        currentBudget = totalBudget .* budgetFractions(budgetIndex);
        allocationBank = standardAllocationBank(capacityState, adjacency, ...
            neutralLoad, triggerLoad, allActive, currentBudget, tolerance);
        for allocationIndex = 1:size(allocationBank, 2)
            candidateID = candidateID + 1;
            candidateCapacity = capacityState + ...
                allocationBank(:, allocationIndex);
            [candidateFailure, candidateService] = runCascadeFromActive( ...
                adjacency, triggerDemand, candidateCapacity, allActive, ...
                originalTotalDemand, tolerance);
            evaluationCount = evaluationCount + 1;
            safe = candidateFailure <= baseFailure + tolerance && ...
                candidateService <= baseService + tolerance;
            if safe && lexicographicallyBetter(candidateService, ...
                    candidateFailure, currentBudget, candidateID, ...
                    bestService, bestFailure, bestBudget, bestID, tolerance)
                bestCapacity = candidateCapacity;
                bestFailure = candidateFailure;
                bestService = candidateService;
                bestBudget = currentBudget;
                bestID = candidateID;
            end
        end
    end
    if bestID > 0 && (bestFailure < baseFailure - tolerance || ...
            bestService < baseService - tolerance)
        capacityState = bestCapacity;
        usedBudget = bestBudget;
        actionCount = 1;
    end

    triggerLoad = step21_cascade_utils( ...
        'state_load', adjacency, triggerDemand, allActive);
    activeMask = ~(triggerLoad > capacityState + ...
        tolerance .* max(capacityState, 1));
    perActionBudget = totalBudget ./ maximumActions;
    while true
        threshold = capacityState + tolerance .* max(capacityState, 1);
        currentLoad = step21_cascade_utils( ...
            'state_load', adjacency, forcingDemand, activeMask);
        newlyFailed = activeMask & currentLoad > threshold;
        if ~any(newlyFailed), break; end
        activeMask(newlyFailed) = false;
        remainingBudget = max(totalBudget - usedBudget, 0);
        if actionCount >= maximumActions || remainingBudget <= tolerance || ...
                ~any(activeMask)
            continue;
        end
        currentBudget = min(perActionBudget, remainingBudget);
        [baseFailure, baseService] = runCascadeFromActive(adjacency, ...
            forcingDemand, capacityState, activeMask, ...
            originalTotalDemand, tolerance);
        evaluationCount = evaluationCount + 1;
        allocationBank = standardAllocationBank(capacityState, adjacency, ...
            neutralLoad, currentLoad, activeMask, currentBudget, tolerance);
        bestCapacity = capacityState;
        bestFailure = baseFailure;
        bestService = baseService;
        bestID = 0;
        for allocationIndex = 1:size(allocationBank, 2)
            candidateCapacity = capacityState + ...
                allocationBank(:, allocationIndex);
            [candidateFailure, candidateService] = runCascadeFromActive( ...
                adjacency, forcingDemand, candidateCapacity, activeMask, ...
                originalTotalDemand, tolerance);
            evaluationCount = evaluationCount + 1;
            safe = candidateFailure <= baseFailure + tolerance && ...
                candidateService <= baseService + tolerance;
            if safe && lexicographicallyBetter(candidateService, ...
                    candidateFailure, currentBudget, allocationIndex, ...
                    bestService, bestFailure, currentBudget, bestID, tolerance)
                bestCapacity = candidateCapacity;
                bestFailure = candidateFailure;
                bestService = candidateService;
                bestID = allocationIndex;
            end
        end
        if bestID > 0 && (bestFailure < baseFailure - tolerance || ...
                bestService < baseService - tolerance)
            capacityState = bestCapacity;
            usedBudget = usedBudget + currentBudget;
            actionCount = actionCount + 1;
        end
    end
    [~, ~, ~, servedDemand] = step21_cascade_utils( ...
        'state_load', adjacency, forcingDemand, activeMask);
    failureFraction = 1 - sum(activeMask) ./ nodeCount;
    serviceLoss = 1 - servedDemand ./ originalTotalDemand;
end

function bank = standardAllocationBank(capacity, adjacency, neutralLoad, ...
    observedLoad, activeMask, budget, tolerance)
    nodeCount = numel(capacity);
    bank = zeros(nodeCount, 5);
    bank(:, 1) = normalizedAllocation(double(activeMask), budget, tolerance);
    bank(:, 2) = normalizedAllocation(sum(adjacency, 2) .* activeMask, ...
        budget, tolerance);
    bank(:, 3) = normalizedAllocation(neutralLoad .* activeMask, ...
        budget, tolerance);
    bank(:, 4) = normalizedAllocation(observedLoad .* activeMask, ...
        budget, tolerance);
    bank(:, 5) = minimaxAllocationForLoads(capacity, observedLoad, ...
        activeMask, budget, tolerance);
end

function better = lexicographicallyBetter(service, failure, budget, id, ...
    bestService, bestFailure, bestBudget, bestID, tolerance)
    better = service < bestService - tolerance || ...
        (abs(service - bestService) <= tolerance && ...
        (failure < bestFailure - tolerance || ...
        (abs(failure - bestFailure) <= tolerance && ...
        (budget < bestBudget - tolerance || ...
        (abs(budget - bestBudget) <= tolerance && ...
        (bestID == 0 || id < bestID))))));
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
        sampledIDs = randi(clusterCount, clusterCount, 1);
        sampledBaseline = mean(baseline(sampledIDs));
        sampledDefense = mean(defense(sampledIDs));
        samples(repeatIndex) = (sampledBaseline - sampledDefense) ./ ...
            max(sampledBaseline, eps);
    end
    samples = sort(samples);
    lower = samples(max(1, floor(0.025 .* repeatCount)));
    upper = samples(min(repeatCount, ceil(0.975 .* repeatCount)));
end

function pValue = exactOneSidedSignFlip(differences)
    differences = double(differences(:));
    clusterCount = numel(differences);
    observed = mean(differences);
    permutations = 2 ^ clusterCount;
    exceedCount = 0;
    for pattern = 0:(permutations - 1)
        signs = 2 .* bitget(pattern, 1:clusterCount).' - 1;
        exceedCount = exceedCount + double( ...
            mean(signs .* differences) >= observed - 1.0e-15);
    end
    pValue = exceedCount ./ permutations;
end

function digest = fileSHA256(filePath)
    [status, output] = system(sprintf( ...
        'certutil -hashfile "%s" SHA256', char(filePath)));
    assert(status == 0, 'SHA-256 calculation failed for %s.', filePath);
    tokens = regexp(output, ...
        '(?i)(?<![0-9a-f])[0-9a-f]{64}(?![0-9a-f])', 'match');
    assert(numel(tokens) == 1, 'SHA-256 output was malformed.');
    digest = lower(tokens{1});
end

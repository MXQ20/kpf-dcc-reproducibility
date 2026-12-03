function run_real_od_baseline_benchmark()
%RUN_REAL_OD_BASELINE_BENCHMARK
% Frozen descriptive benchmark on measurement-derived static OD structure.

clc;

scriptDirectory = fileparts(mfilename('fullpath'));
packageRoot = fileparts(fileparts(scriptDirectory));
inputDirectory = fullfile(packageRoot, 'data', 'inputs');
archivedResultDirectory = fullfile(packageRoot, 'results', 'static_od');
assert(isfile(fullfile(scriptDirectory, 'PROTOCOL.md')), ...
    'The frozen benchmark protocol is missing.');
assert(isfolder(inputDirectory) && isfolder(archivedResultDirectory), ...
    'Released inputs or archived static-OD results are missing.');
addpath(fullfile(packageRoot, 'code', 'cascade'));
addpath(fullfile(packageRoot, 'code', 'controller'));

files.BB = fullfile(inputDirectory, ...
    'Step24BB_sndlib_communication_bundle.mat');
files.Step14 = fullfile(inputDirectory, ...
    'Step14_OD_demand_injection_and_routing_response.mat');
files.Step18 = fullfile(inputDirectory, ...
    'Step18_five_signal_source_ablation_cascade.mat');
files.Step19 = fullfile(inputDirectory, ...
    'Step19_multinode_trigger_postforcing_causal_test.mat');
fileNames = fieldnames(files);
for fileIndex = 1:numel(fileNames)
    assert(isfile(files.(fileNames{fileIndex})), ...
        'A required frozen input is missing.');
end

bb = load(files.BB, 'topologyLabels', 'networkAdjacency', ...
    'targetClusterAssignments', 'realDemandMatrix', ...
    'realDemandPairVectors');
source = load(files.Step14, 'rankMatchedSourceTemplates', 'sourceClusterID');
step18 = load(files.Step18, 'analysisConfiguration');
step19 = load(files.Step19, 'snapshotIndices', ...
    'snapshotClusterPermutation');

networkLabels = cellstr(string(bb.topologyLabels(:)));
assert(numel(networkLabels) >= 2 && ...
    isequal(networkLabels(1:2), {'Abilene'; 'Germany50'}), ...
    'The expected Abilene/Germany50 order changed.');
networkAdjacency = bb.networkAdjacency(:);
targetGroups = bb.targetClusterAssignments(:);
nativeDemandMatrix = bb.realDemandMatrix(:);
nativeDemandPairs = bb.realDemandPairVectors(:);
assert(double(step18.analysisConfiguration.HighResponseMappingIndex) == 1, ...
    'The frozen high-response mapping changed.');

sourceSignalTemplates = cat(3, ...
    double(source.rankMatchedSourceTemplates(:, :, 3)), ...
    double(source.rankMatchedSourceTemplates(:, :, 4)));
sourceClusterID = double(source.sourceClusterID(:));
sourceClusterLabels = unique(sourceClusterID, 'sorted');
snapshotIndices = double(step19.snapshotIndices(:).');
snapshotPermutation = double(step19.snapshotClusterPermutation);

defenseCapacityMargin = 0.25;
capacityBudgetFraction = 0.50;
disturbanceStrength = 0.20;
maximumActions = 3;
pretriggerBudgetFractions = [0.25, 0.50, 0.75, 1.00];
selectedSnapshotPosition = 66;
tolerance = 1.0e-10;
triggerLabels = {'Independent chaos'; 'Cluster-Laplacian chaos'};
forcingLabels = {'Real default OD'; 'Independent chaos'; ...
    'Cluster-Laplacian chaos'; 'Mixed independent-cluster chaos'; ...
    'Centrality-localized chaos'; 'Temporal-burst chaos'; ...
    'Signed-dual-lobe chaos'};
methodLabels = {'Uniform'; 'Degree'; 'Load'; 'Minimax'; 'CF-3'; 'KPF-DCC'};
methodCount = numel(methodLabels);

scenarioCount = 2 * numel(triggerLabels) * numel(forcingLabels);
networkColumn = strings(scenarioCount, 1);
nodeCountColumn = zeros(scenarioCount, 1);
triggerColumn = strings(scenarioCount, 1);
forcingColumn = strings(scenarioCount, 1);
failure = zeros(scenarioCount, methodCount);
serviceLoss = zeros(scenarioCount, methodCount);
actions = zeros(scenarioCount, methodCount);
usedBudget = zeros(scenarioCount, methodCount);
runtimeSeconds = nan(scenarioCount, methodCount);
maximumUniformMismatch = 0.0;
maximumBudgetExcess = 0.0;
scenarioRow = 0;

for networkIndex = 1:2
    adjacency = logical(networkAdjacency{networkIndex});
    nodeCount = size(adjacency, 1);
    [routingMatrix, pairSource, pairTarget] = ...
        step21_cascade_utils('build_routing', adjacency);
    pairCount = numel(pairSource);
    neutralDemand = double(nativeDemandMatrix{networkIndex});
    neutralPairVector = double(nativeDemandPairs{networkIndex}(:));
    baselineLoad = routingMatrix * neutralPairVector;
    positiveBaselineLoad = baselineLoad(baselineLoad > tolerance);
    assert(~isempty(positiveBaselineLoad), 'No positive baseline load.');
    actionBudget = capacityBudgetFraction * median(positiveBaselineLoad);
    foundationCapacity = (1 + defenseCapacityMargin) .* baselineLoad;
    degreeVector = sum(adjacency, 2);
    targetGroupID = double(targetGroups{networkIndex}(:));
    targetSignals = mapSignalsVariableSize(adjacency, ...
        sourceSignalTemplates, sourceClusterID, sourceClusterLabels, ...
        targetGroupID, snapshotIndices, snapshotPermutation);
    forwardIndex = sub2ind([nodeCount, nodeCount], pairSource, pairTarget);
    reverseIndex = sub2ind([nodeCount, nodeCount], pairTarget, pairSource);
    [demandMatrices, demandPairVectors] = localRealDemandFields( ...
        neutralPairVector, targetSignals, selectedSnapshotPosition, ...
        disturbanceStrength, pairSource, pairTarget, forwardIndex, ...
        reverseIndex, nodeCount, baselineLoad, tolerance);
    intactLoads = routingMatrix * demandPairVectors;
    originalTotalDemand = sum(neutralPairVector);

    archivedFile = fullfile(archivedResultDirectory, sprintf( ...
        'kpf_n%02d_%s.csv', networkIndex, ...
        lower(regexprep(networkLabels{networkIndex}, '[^A-Za-z0-9]+', '-'))));
    assert(isfile(archivedFile), 'Archived KPF scenario results are missing.');
    archived = readtable(archivedFile, 'TextType', 'string');
    assert(height(archived) == 14, 'Archived scenario count changed.');

    uniformAllocation = zeros(nodeCount, 1);
    degreeAllocation = normalizedAllocation(degreeVector, ...
        actionBudget, tolerance);
    loadAllocation = normalizedAllocation(baselineLoad, ...
        actionBudget, tolerance);

    for triggerIndex = 1:numel(triggerLabels)
        triggerDemand = demandMatrices(:, :, triggerIndex + 1);
        triggerLoad = intactLoads(:, triggerIndex + 1);
        minimaxAllocation = minimaxAllocationForLoads( ...
            foundationCapacity, [baselineLoad, triggerLoad], ...
            true(nodeCount, 1), actionBudget, tolerance);
        capacityBank = {foundationCapacity + uniformAllocation, ...
            foundationCapacity + degreeAllocation, ...
            foundationCapacity + loadAllocation, ...
            foundationCapacity + minimaxAllocation};
        triggerMasks = cell(4, 1);
        for staticIndex = 1:4
            threshold = capacityBank{staticIndex} + ...
                tolerance .* max(capacityBank{staticIndex}, 1);
            triggerMasks{staticIndex} = triggerLoad > threshold;
        end

        for forcingIndex = 1:numel(forcingLabels)
            scenarioRow = scenarioRow + 1;
            forcingDemand = demandMatrices(:, :, forcingIndex);
            for staticIndex = 1:4
                [failure(scenarioRow, staticIndex), ...
                    serviceLoss(scenarioRow, staticIndex)] = runCascade( ...
                    adjacency, forcingDemand, capacityBank{staticIndex}, ...
                    triggerMasks{staticIndex}, originalTotalDemand, tolerance);
            end
            actions(scenarioRow, 2:4) = 1;
            usedBudget(scenarioRow, 2:4) = actionBudget;

            timerValue = tic;
            [failure(scenarioRow, 5), serviceLoss(scenarioRow, 5), ...
                actions(scenarioRow, 5), usedBudget(scenarioRow, 5)] = ...
                runGreedyCounterfactual3(adjacency, neutralDemand, ...
                triggerDemand, forcingDemand, foundationCapacity, ...
                baselineLoad, originalTotalDemand, actionBudget, ...
                maximumActions, pretriggerBudgetFractions, tolerance);
            runtimeSeconds(scenarioRow, 5) = toc(timerValue);

            archivedRows = string(archived.Trigger) == ...
                string(triggerLabels{triggerIndex}) & ...
                string(archived.Forcing) == string(forcingLabels{forcingIndex});
            assert(sum(archivedRows) == 1, ...
                'Archived scenario identity is not unique.');
            failure(scenarioRow, 6) = archived.FullKPFFailure(archivedRows);
            serviceLoss(scenarioRow, 6) = ...
                archived.FullKPFServiceLoss(archivedRows);
            actions(scenarioRow, 6) = archived.FullActions(archivedRows);
            usedBudget(scenarioRow, 6) = archived.FullUsedBudget(archivedRows);
            maximumUniformMismatch = max(maximumUniformMismatch, max(abs([ ...
                failure(scenarioRow, 1) - archived.UniformFailure(archivedRows), ...
                serviceLoss(scenarioRow, 1) - ...
                archived.UniformServiceLoss(archivedRows)])));
            maximumBudgetExcess = max(maximumBudgetExcess, ...
                max(usedBudget(scenarioRow, :) - actionBudget));

            networkColumn(scenarioRow) = string(networkLabels{networkIndex});
            nodeCountColumn(scenarioRow) = nodeCount;
            triggerColumn(scenarioRow) = string(triggerLabels{triggerIndex});
            forcingColumn(scenarioRow) = string(forcingLabels{forcingIndex});
        end
    end
    fprintf('%s complete.\n', networkLabels{networkIndex});
end
assert(scenarioRow == scenarioCount, 'Scenario loop ended early.');
assert(maximumUniformMismatch <= tolerance, ...
    'Uniform replay does not match the archived empirical run.');
assert(maximumBudgetExcess <= 100 * tolerance, ...
    'A method exceeded the shared maximum budget.');

scenarioTable = table(networkColumn, nodeCountColumn, triggerColumn, ...
    forcingColumn, 'VariableNames', ...
    {'Network', 'NodeCount', 'Trigger', 'Forcing'});
for methodIndex = 1:methodCount
    prefix = matlab.lang.makeValidName(methodLabels{methodIndex});
    scenarioTable.(prefix + "Failure") = failure(:, methodIndex);
    scenarioTable.(prefix + "ServiceLoss") = serviceLoss(:, methodIndex);
    scenarioTable.(prefix + "Actions") = actions(:, methodIndex);
    scenarioTable.(prefix + "UsedBudget") = usedBudget(:, methodIndex);
    scenarioTable.(prefix + "RuntimeSeconds") = ...
        runtimeSeconds(:, methodIndex);
end

summaryRows = cell(methodCount, 1);
uniformFailure = failure(:, 1);
uniformService = serviceLoss(:, 1);
for methodIndex = 1:methodCount
    meanFailure = mean(failure(:, methodIndex));
    meanService = mean(serviceLoss(:, methodIndex));
    failureBenefit = mean(uniformFailure - failure(:, methodIndex));
    serviceBenefit = mean(uniformService - serviceLoss(:, methodIndex));
    anyAdverse = failure(:, methodIndex) > uniformFailure + tolerance | ...
        serviceLoss(:, methodIndex) > uniformService + tolerance;
    jointAdverse = failure(:, methodIndex) > uniformFailure + tolerance & ...
        serviceLoss(:, methodIndex) > uniformService + tolerance;
    summaryRows{methodIndex} = table(string(methodLabels{methodIndex}), ...
        meanFailure, meanService, 100 * failureBenefit, ...
        100 * serviceBenefit, mean(actions(:, methodIndex)), ...
        mean(usedBudget(:, methodIndex)), sum(anyAdverse), ...
        sum(jointAdverse), 'VariableNames', {'Method', ...
        'MeanFailureFraction', 'MeanServiceLossFraction', ...
        'FailureBenefitPercentagePoints', ...
        'ServiceBenefitPercentagePoints', 'MeanActions', ...
        'MeanUsedBudget', 'AnyEndpointAdverseCount', ...
        'BothEndpointsAdverseCount'});
end
methodSummary = vertcat(summaryRows{:});

networkSummaryRows = cell(2 * methodCount, 1);
rowIndex = 0;
for networkIndex = 1:2
    rows = networkColumn == string(networkLabels{networkIndex});
    for methodIndex = 1:methodCount
        rowIndex = rowIndex + 1;
        anyAdverse = failure(rows, methodIndex) > uniformFailure(rows) + tolerance | ...
            serviceLoss(rows, methodIndex) > uniformService(rows) + tolerance;
        networkSummaryRows{rowIndex} = table( ...
            string(networkLabels{networkIndex}), ...
            string(methodLabels{methodIndex}), sum(rows), ...
            mean(failure(rows, methodIndex)), ...
            mean(serviceLoss(rows, methodIndex)), ...
            mean(usedBudget(rows, methodIndex)), sum(anyAdverse), ...
            'VariableNames', {'Network', 'Method', 'ScenarioCount', ...
            'MeanFailureFraction', 'MeanServiceLossFraction', ...
            'MeanUsedBudget', 'AnyEndpointAdverseCount'});
    end
end
networkSummary = vertcat(networkSummaryRows{:});

outputDirectory = fullfile(scriptDirectory, 'output');
if ~isfolder(outputDirectory), mkdir(outputDirectory); end
writetable(scenarioTable, fullfile(outputDirectory, 'scenario_results.csv'));
writetable(methodSummary, fullfile(outputDirectory, 'method_summary.csv'));
writetable(networkSummary, fullfile(outputDirectory, 'network_summary.csv'));
save(fullfile(outputDirectory, 'real_od_baseline_benchmark.mat'), ...
    'scenarioTable', 'methodSummary', 'networkSummary', ...
    'maximumUniformMismatch', 'maximumBudgetExcess', '-v7.3');

audit = struct();
audit.Protocol = 'measurement-derived-od-baseline-benchmark-v1';
audit.EvidenceRole = 'RETROSPECTIVE_DESCRIPTIVE';
audit.ScenarioCount = scenarioCount;
audit.Networks = networkLabels(1:2);
audit.Methods = methodLabels;
audit.MaximumUniformMismatch = maximumUniformMismatch;
audit.MaximumBudgetExcess = maximumBudgetExcess;
audit.SoftwarePass = maximumUniformMismatch <= tolerance && ...
    maximumBudgetExcess <= 100 * tolerance && ...
    all(isfinite(failure), 'all') && all(isfinite(serviceLoss), 'all');
audit.CF3MeanRuntimeSeconds = mean(runtimeSeconds(:, 5), 'omitnan');
audit.CoreSource = fullfile(packageRoot, 'code', 'controller', ...
    'henon_step24at_current_od_core.m');
audit.ArchivedKPFSource = archivedResultDirectory;
fid = fopen(fullfile(outputDirectory, 'audit.json'), 'w');
assert(fid >= 0, 'Could not create audit JSON.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, '%s\n', jsonencode(audit, PrettyPrint=true));
clear cleanup;

disp(methodSummary);
fprintf('Maximum Uniform mismatch: %.3e\n', maximumUniformMismatch);
fprintf('Maximum budget excess: %.3e\n', maximumBudgetExcess);
fprintf('Software pass: %d\n', audit.SoftwarePass);
assert(audit.SoftwarePass, 'Real-OD baseline benchmark failed its audit.');
end

function [demandMatrices, demandPairVectors] = localRealDemandFields( ...
    neutralPairVector, targetSignals, snapshotPosition, disturbanceStrength, ...
    pairSource, pairTarget, forwardLinearIndex, reverseLinearIndex, ...
    nodeCount, baselineLoad, tolerance)
forcingCount = 7;
pairCount = numel(neutralPairVector);
demandMatrices = zeros(nodeCount, nodeCount, forcingCount);
demandPairVectors = repmat(double(neutralPairVector(:)), 1, forcingCount);
neutralMatrix = zeros(nodeCount);
neutralMatrix(forwardLinearIndex) = neutralPairVector;
neutralMatrix(reverseLinearIndex) = neutralPairVector;
demandMatrices(:, :, 1) = neutralMatrix;
for signalIndex = 1:2
    nodeSignal = targetSignals(:, snapshotPosition, signalIndex);
    [demandPairVectors(:, signalIndex + 1), ...
        demandMatrices(:, :, signalIndex + 1)] = perturbRealDemand( ...
        neutralPairVector, nodeSignal, disturbanceStrength, pairSource, ...
        pairTarget, forwardLinearIndex, reverseLinearIndex, nodeCount);
end
independentSignal = targetSignals(:, snapshotPosition, 1);
clusterSignal = targetSignals(:, snapshotPosition, 2);
referencePeak = max(max(abs(independentSignal)), tolerance);
mixedSignal = normalizePeak(0.5 .* (independentSignal + clusterSignal), ...
    referencePeak, tolerance);
[demandPairVectors(:, 4), demandMatrices(:, :, 4)] = perturbRealDemand( ...
    neutralPairVector, mixedSignal, disturbanceStrength, pairSource, ...
    pairTarget, forwardLinearIndex, reverseLinearIndex, nodeCount);
normalizedCentrality = baselineLoad ./ max(max(baselineLoad), tolerance);
localizedSignal = normalizePeak(independentSignal .* ...
    (0.5 + 0.5 .* normalizedCentrality), referencePeak, tolerance);
[demandPairVectors(:, 5), demandMatrices(:, :, 5)] = perturbRealDemand( ...
    neutralPairVector, localizedSignal, disturbanceStrength, pairSource, ...
    pairTarget, forwardLinearIndex, reverseLinearIndex, nodeCount);
clusterAbs = abs(clusterSignal);
burstSignal = normalizePeak(independentSignal .* ...
    (0.35 + 0.65 .* clusterAbs ./ max(max(clusterAbs), tolerance)), ...
    referencePeak, tolerance);
[demandPairVectors(:, 6), demandMatrices(:, :, 6)] = perturbRealDemand( ...
    neutralPairVector, burstSignal, disturbanceStrength, pairSource, ...
    pairTarget, forwardLinearIndex, reverseLinearIndex, nodeCount);
dualLobeSignal = normalizePeak(sign(clusterSignal) .* ...
    abs(independentSignal - clusterSignal), referencePeak, tolerance);
[demandPairVectors(:, 7), demandMatrices(:, :, 7)] = perturbRealDemand( ...
    neutralPairVector, dualLobeSignal, disturbanceStrength, pairSource, ...
    pairTarget, forwardLinearIndex, reverseLinearIndex, nodeCount);
assert(size(demandPairVectors, 1) == pairCount, 'OD pair count changed.');
end

function signal = normalizePeak(signal, referencePeak, tolerance)
signal = signal .* referencePeak ./ max(max(abs(signal)), tolerance);
end

function targetSignals = mapSignalsVariableSize(adjacency, ...
    sourceSignalTemplates, sourceClusterID, sourceClusterLabels, ...
    targetGroupID, snapshotIndices, snapshotPermutation)
nodeCount = numel(targetGroupID);
snapshotCount = numel(snapshotIndices);
signalCount = size(sourceSignalTemplates, 3);
groupCount = numel(sourceClusterLabels);
targetSignals = zeros(nodeCount, snapshotCount, signalCount);
for snapshotIndex = 1:snapshotCount
    sourceTimeIndex = snapshotIndices(snapshotIndex);
    for targetGroupIndex = 1:groupCount
        sourceGroupIndex = snapshotPermutation(snapshotIndex, targetGroupIndex);
        sourceNodes = find(sourceClusterID == sourceClusterLabels(sourceGroupIndex));
        targetNodes = find(targetGroupID == targetGroupIndex);
        targetNodes = fiedlerOrderWithinGroup(adjacency, targetNodes);
        sourcePosition = linspace(0, 1, numel(sourceNodes));
        targetPosition = linspace(0, 1, numel(targetNodes));
        for signalIndex = 1:signalCount
            sourceValues = double(sourceSignalTemplates( ...
                sourceNodes, sourceTimeIndex, signalIndex));
            if numel(sourceNodes) == 1
                targetValues = repmat(sourceValues, numel(targetNodes), 1);
            else
                targetValues = interp1(sourcePosition, sourceValues(:), ...
                    targetPosition, 'linear').';
            end
            targetSignals(targetNodes, snapshotIndex, signalIndex) = ...
                targetValues(:);
        end
    end
end
end

function orderedNodes = fiedlerOrderWithinGroup(adjacency, groupNodes)
groupNodes = double(groupNodes(:));
if numel(groupNodes) <= 1, orderedNodes = groupNodes; return; end
nodeCount = size(adjacency, 1);
laplacian = diag(sum(double(adjacency), 2)) - double(adjacency);
[vectors, values] = eig(laplacian);
[eigenvalues, order] = sort(real(diag(values)), 'ascend');
vectors = real(vectors(:, order));
if numel(eigenvalues) < 2 || eigenvalues(2) <= 1.0e-10
    orderedNodes = sort(groupNodes); return;
end
fiedler = vectors(:, 2);
[~, signIndex] = max(abs(fiedler));
if fiedler(signIndex) < 0, fiedler = -fiedler; end
[~, fullOrder] = sortrows([fiedler, (1:nodeCount).'], [1, 2]);
orderedNodes = fullOrder(ismember(fullOrder, groupNodes));
end

function [pairDemand, demandMatrix] = perturbRealDemand( ...
    basePairDemand, nodeSignal, eta, pairSource, pairTarget, ...
    forwardLinearIndex, reverseLinearIndex, nodeCount)
nodeMultiplier = 1 + eta .* double(nodeSignal(:));
assert(all(nodeMultiplier > 0), 'A node multiplier became nonpositive.');
basePairDemand = double(basePairDemand(:));
pairDemand = basePairDemand .* nodeMultiplier(pairSource) .* ...
    nodeMultiplier(pairTarget);
pairDemand = pairDemand .* sum(basePairDemand) ./ sum(pairDemand);
demandMatrix = zeros(nodeCount);
demandMatrix(forwardLinearIndex) = pairDemand;
demandMatrix(reverseLinearIndex) = pairDemand;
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
    allocation(eligible) = allocation(eligible) + remainder ./ sum(eligible);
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

function [failureFraction, serviceLoss, actionCount, usedBudget] = ...
    runGreedyCounterfactual3(adjacency, neutralDemand, triggerDemand, ...
    forcingDemand, foundationCapacity, neutralLoad, originalTotalDemand, ...
    totalBudget, maximumActions, budgetFractions, tolerance)
nodeCount = size(adjacency, 1);
allActive = true(nodeCount, 1);
triggerLoad = step21_cascade_utils( ...
    'state_load', adjacency, triggerDemand, allActive);
capacityState = double(foundationCapacity(:));
actionCount = 0;
usedBudget = 0.0;

[baseFailure, baseService] = runCascadeFromActive(adjacency, ...
    triggerDemand, capacityState, allActive, originalTotalDemand, tolerance);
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
        candidateCapacity = capacityState + allocationBank(:, allocationIndex);
        [candidateFailure, candidateService] = runCascadeFromActive( ...
            adjacency, triggerDemand, candidateCapacity, allActive, ...
            originalTotalDemand, tolerance);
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
        forcingDemand, capacityState, activeMask, originalTotalDemand, tolerance);
    allocationBank = standardAllocationBank(capacityState, adjacency, ...
        neutralLoad, currentLoad, activeMask, currentBudget, tolerance);
    bestCapacity = capacityState;
    bestFailure = baseFailure;
    bestService = baseService;
    bestID = 0;
    for allocationIndex = 1:size(allocationBank, 2)
        candidateCapacity = capacityState + allocationBank(:, allocationIndex);
        [candidateFailure, candidateService] = runCascadeFromActive( ...
            adjacency, forcingDemand, candidateCapacity, activeMask, ...
            originalTotalDemand, tolerance);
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


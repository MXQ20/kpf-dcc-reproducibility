function outputFile = generate_holdout_inputs_v1(outputDirectory)
%GENERATE_HOLDOUT_INPUTS_V1 Create untouched synthetic Stage C inputs only.
% This function generates topology and outcome-independent target mappings.
% It never calls a cascade simulator, Uniform controller, or KPF controller.
% Run it only after the Stage C preregistration and seed inventory are frozen.

scriptDirectory = fileparts(mfilename('fullpath'));
packageRoot = fileparts(fileparts(scriptDirectory));
inputDirectory = fullfile(packageRoot, 'data', 'inputs');
addpath(scriptDirectory, '-end');

if nargin < 1 || isempty(outputDirectory)
    outputDirectory = fullfile(packageRoot, 'tests', 'output', ...
        'generated_holdout_inputs');
end
outputDirectory = char(string(outputDirectory));
if ~isfolder(outputDirectory), mkdir(outputDirectory); end
outputFile = fullfile(outputDirectory, ...
    'henon_continuation_ensemble_holdout_synthetic_h01_h06.mat');
inventoryFile = fullfile(outputDirectory, ...
    'HOLDOUT_SYNTHETIC_NETWORK_INVENTORY.csv');
assert(~isfile(outputFile) && ~isfile(inventoryFile), ...
    'A frozen holdout input already exists; regeneration is forbidden.');

referenceStep18File = fullfile(inputDirectory, ...
    'Step18_five_signal_source_ablation_cascade.mat');
referenceStep19File = fullfile(inputDirectory, ...
    'Step19_multinode_trigger_postforcing_causal_test.mat');
referenceBlindFile = fullfile(inputDirectory, ...
    'henon_blind_networks_r11_r12.mat');
expectedReferenceHashes = struct( ...
    'Step18', 'F1ED961BBAE201E36C8577656DC08C9278486B746ABA07B34C20412255A1B2AA', ...
    'Step19', 'AEBBCE955273A27A80173C289B7F653C438906013BC1C11B9A2A7FB8315CF56F', ...
    'Blind', '2302F0F21E380B4DB459978B5E872579D5960928799CE6CDD30F9F3034845AF4');
assert(isfile(referenceStep18File) && isfile(referenceStep19File) && ...
    isfile(referenceBlindFile), 'Frozen generator-regression inputs are missing.');
assert(strcmp(localSHA256(referenceStep18File), ...
    expectedReferenceHashes.Step18), 'Frozen Step 18 input changed.');
assert(strcmp(localSHA256(referenceStep19File), ...
    expectedReferenceHashes.Step19), 'Frozen Step 19 input changed.');
assert(strcmp(localSHA256(referenceBlindFile), ...
    expectedReferenceHashes.Blind), 'Frozen R11--R12 input changed.');

reference = load(referenceStep19File, 'topologyLabels', ...
    'networkAdjacency', 'targetClusterAssignments', 'snapshotIndices', ...
    'snapshotClusterPermutation');
blind = load(referenceBlindFile, 'topologyLabels', 'blindRealizations', ...
    'blindNetworkAdjacency', 'blindTargetClusterAssignments');
step18 = load(referenceStep18File, 'analysisConfiguration');
topologyLabels = cellstr(string(reference.topologyLabels(:)));
assert(isequal(topologyLabels(:), {'ER'; 'WS'; 'BA'}), ...
    'Frozen topology order changed.');
assert(isequal(cellstr(string(blind.topologyLabels(:))), topologyLabels), ...
    'R11--R12 topology order differs from the frozen reference.');
assert(double(step18.analysisConfiguration.HighResponseMappingIndex) == 1, ...
    'Frozen high-response mapping index changed.');

configuration = struct();
configuration.Protocol = 'henon-continuation-ensemble-holdout-input-v1';
configuration.EvidenceRole = 'PROSPECTIVE_HOLDOUT_INPUT_ONLY';
configuration.ControllerExecuted = false;
configuration.NodeCount = 100;
configuration.TargetMeanDegree = 6;
configuration.ERProbability = 6 / 99;
configuration.WSNeighborCount = 6;
configuration.WSRewiringProbability = 0.10;
configuration.BAEdgesPerNewNode = 3;
configuration.BAInitialCliqueSize = 4;
configuration.SourceClusterCount = 4;
configuration.ResponseSubspaceDimension = 10;
configuration.RandomMappingReplicates = 5;
configuration.RandomPartitionSamples = 500;
configuration.ProjectionSearchDirections = 500;
configuration.GreedySwapProposals = 50000;
configuration.HoldoutCountPerTopology = 6;
configuration.SelectedSnapshotPosition = 66;
configuration.ScreeningSnapshotPositions = [6, 42, 72];
configuration.ScreeningPanelSize = 7;
configuration.LegacyNetworkSeedBase = 20260802;
configuration.LegacyMappingSeedBase = 20261700;

% A new, disjoint seed namespace is used instead of extending R13 upward.
networkSeeds = [310000001:310000006; ...
                310010001:310010006; ...
                310020001:310020006];
mappingSeeds = [320000001:320000006; ...
                320010001:320010006; ...
                320020001:320020006];
assert(numel(unique([networkSeeds(:); mappingSeeds(:)])) == 36, ...
    'Holdout seeds are not globally unique.');
assert(all([networkSeeds(:); mappingSeeds(:)] > 0) && ...
    all([networkSeeds(:); mappingSeeds(:)] < 2^32), ...
    'A holdout seed is outside the MATLAB twister range.');

% Reproduce four already-opened inputs before any new input is accepted.
legacyRealizations = [1, 10, 11, 12];
legacyAdjacencyMismatch = zeros(3, numel(legacyRealizations));
legacyMappingMismatch = zeros(3, numel(legacyRealizations));
blindRealizations = double(blind.blindRealizations(:).');
for topologyIndex = 1:numel(topologyLabels)
    for legacyPosition = 1:numel(legacyRealizations)
        realization = legacyRealizations(legacyPosition);
        legacyNetworkSeed = configuration.LegacyNetworkSeedBase + ...
            (topologyIndex - 1) * 10000 + realization - 1;
        legacyMappingSeed = configuration.LegacyMappingSeedBase + ...
            (topologyIndex - 1) * 10000 + realization - 1;
        [adjacency, mapping] = generateNetworkAndMapping( ...
            topologyLabels{topologyIndex}, legacyNetworkSeed, ...
            legacyMappingSeed, configuration);
        if realization <= 10
            storedAdjacency = logical(reference.networkAdjacency{ ...
                topologyIndex, realization});
            storedMapping = getStoredHighMapping( ...
                reference.targetClusterAssignments, topologyIndex, ...
                realization, 1);
        else
            blindPosition = find(blindRealizations == realization, 1);
            assert(~isempty(blindPosition), ...
                'A frozen legacy realization is absent from the blind bundle.');
            storedAdjacency = logical(blind.blindNetworkAdjacency{ ...
                topologyIndex, blindPosition});
            storedMapping = double(blind.blindTargetClusterAssignments{ ...
                topologyIndex, blindPosition}(:));
        end
        legacyAdjacencyMismatch(topologyIndex, legacyPosition) = ...
            nnz(xor(adjacency, storedAdjacency));
        legacyMappingMismatch(topologyIndex, legacyPosition) = ...
            nnz(mapping.TargetGroupID(:) ~= storedMapping(:));
    end
end
assert(all(legacyAdjacencyMismatch == 0, 'all'), ...
    'Generator failed the R01/R10/R11/R12 adjacency regression gate.');
assert(all(legacyMappingMismatch == 0, 'all'), ...
    'Generator failed the R01/R10/R11/R12 mapping regression gate.');

holdoutIDs = compose('H%02d', 1:configuration.HoldoutCountPerTopology);
holdoutNetworkAdjacency = cell(3, configuration.HoldoutCountPerTopology);
holdoutTargetClusterAssignments = cell(3, ...
    configuration.HoldoutCountPerTopology);
holdoutNetworkInitialLoad = cell(3, configuration.HoldoutCountPerTopology);
generationAttempts = zeros(3, configuration.HoldoutCountPerTopology);
highResponseScores = zeros(3, configuration.HoldoutCountPerTopology);
acceptedHighSwaps = zeros(3, configuration.HoldoutCountPerTopology);
adjacencySHA256 = strings(3, configuration.HoldoutCountPerTopology);
mappingSHA256 = strings(3, configuration.HoldoutCountPerTopology);
edgeCounts = zeros(3, configuration.HoldoutCountPerTopology);

for topologyIndex = 1:numel(topologyLabels)
    for holdoutIndex = 1:configuration.HoldoutCountPerTopology
        [adjacency, mapping] = generateNetworkAndMapping( ...
            topologyLabels{topologyIndex}, ...
            networkSeeds(topologyIndex, holdoutIndex), ...
            mappingSeeds(topologyIndex, holdoutIndex), configuration);
        holdoutNetworkAdjacency{topologyIndex, holdoutIndex} = adjacency;
        holdoutTargetClusterAssignments{topologyIndex, holdoutIndex} = ...
            mapping.TargetGroupID;
        holdoutNetworkInitialLoad{topologyIndex, holdoutIndex} = ...
            mapping.BaselineLoad;
        generationAttempts(topologyIndex, holdoutIndex) = ...
            mapping.GenerationAttempts;
        highResponseScores(topologyIndex, holdoutIndex) = ...
            mapping.HighResponseScore;
        acceptedHighSwaps(topologyIndex, holdoutIndex) = ...
            mapping.AcceptedHighSwaps;
        adjacencySHA256(topologyIndex, holdoutIndex) = ...
            canonicalArraySHA256(adjacency);
        mappingSHA256(topologyIndex, holdoutIndex) = ...
            canonicalArraySHA256(uint8(mapping.TargetGroupID(:)));
        edgeCounts(topologyIndex, holdoutIndex) = nnz(triu(adjacency, 1));
    end
end

assert(numel(unique(adjacencySHA256(:))) == numel(adjacencySHA256), ...
    'Two holdout networks have identical canonical adjacencies.');
assert(all(cellfun(@(x) isequal(size(x), [100 100]), ...
    holdoutNetworkAdjacency), 'all'), 'A holdout adjacency has invalid size.');
assert(all(cellfun(@(x) isequal(sort(accumarray(x(:), 1)), ...
    25 .* ones(4, 1)), holdoutTargetClusterAssignments), 'all'), ...
    'A holdout mapping is not a balanced 25/25/25/25 partition.');
assert(all(cellfun(@(x) isequal(x, x.') && ~any(diag(x)), ...
    holdoutNetworkAdjacency), 'all'), ...
    'A holdout adjacency is not simple and undirected.');
assert(all(cellfun(@(x) all(isfinite(distances(graph(double(x)))), 'all'), ...
    holdoutNetworkAdjacency), 'all'), 'A holdout adjacency is disconnected.');

snapshotIndices = double(reference.snapshotIndices(:).');
snapshotClusterPermutation = double(reference.snapshotClusterPermutation);
assert(configuration.SelectedSnapshotPosition <= numel(snapshotIndices), ...
    'Evaluation snapshot is absent from the frozen signal record.');
assert(all(configuration.ScreeningSnapshotPositions <= ...
    numel(snapshotIndices)) && ~ismember(configuration.SelectedSnapshotPosition, ...
    configuration.ScreeningSnapshotPositions), ...
    'Screening/evaluation snapshot separation failed.');

lineage = struct();
lineage.ReferenceStep18SHA256 = localSHA256(referenceStep18File);
lineage.ReferenceStep19SHA256 = localSHA256(referenceStep19File);
lineage.ReferenceBlindSHA256 = localSHA256(referenceBlindFile);
lineage.CascadeUtilitySHA256 = localSHA256(fullfile( ...
    scriptDirectory, 'step21_cascade_utils.m'));
lineage.GeneratorSHA256 = localSHA256([mfilename('fullpath') '.m']);
lineage.LegacyRealizations = legacyRealizations;
lineage.LegacyAdjacencyMismatch = legacyAdjacencyMismatch;
lineage.LegacyMappingMismatch = legacyMappingMismatch;
lineage.LegacyRegressionPass = ...
    all(legacyAdjacencyMismatch == 0, 'all') && ...
    all(legacyMappingMismatch == 0, 'all');
lineage.PriorOutcomeComputation = false;

save(outputFile, 'configuration', 'lineage', 'topologyLabels', ...
    'holdoutIDs', 'networkSeeds', 'mappingSeeds', 'snapshotIndices', ...
    'snapshotClusterPermutation', 'holdoutNetworkAdjacency', ...
    'holdoutTargetClusterAssignments', 'holdoutNetworkInitialLoad', ...
    'generationAttempts', 'highResponseScores', 'acceptedHighSwaps', ...
    'adjacencySHA256', 'mappingSHA256', 'edgeCounts', '-v7.3');

rowCount = numel(topologyLabels) * numel(holdoutIDs);
networkIndexColumn = (1:rowCount).';
holdoutIDColumn = strings(rowCount, 1);
topologyColumn = strings(rowCount, 1);
networkSeedColumn = zeros(rowCount, 1);
mappingSeedColumn = zeros(rowCount, 1);
nodeCountColumn = repmat(configuration.NodeCount, rowCount, 1);
edgeCountColumn = zeros(rowCount, 1);
generationAttemptColumn = zeros(rowCount, 1);
highResponseScoreColumn = zeros(rowCount, 1);
acceptedHighSwapColumn = zeros(rowCount, 1);
adjacencyHashColumn = strings(rowCount, 1);
mappingHashColumn = strings(rowCount, 1);
row = 0;
for topologyIndex = 1:numel(topologyLabels)
    for holdoutIndex = 1:numel(holdoutIDs)
        row = row + 1;
        holdoutIDColumn(row) = holdoutIDs(holdoutIndex);
        topologyColumn(row) = topologyLabels{topologyIndex};
        networkSeedColumn(row) = networkSeeds(topologyIndex, holdoutIndex);
        mappingSeedColumn(row) = mappingSeeds(topologyIndex, holdoutIndex);
        edgeCountColumn(row) = edgeCounts(topologyIndex, holdoutIndex);
        generationAttemptColumn(row) = ...
            generationAttempts(topologyIndex, holdoutIndex);
        highResponseScoreColumn(row) = ...
            highResponseScores(topologyIndex, holdoutIndex);
        acceptedHighSwapColumn(row) = ...
            acceptedHighSwaps(topologyIndex, holdoutIndex);
        adjacencyHashColumn(row) = ...
            adjacencySHA256(topologyIndex, holdoutIndex);
        mappingHashColumn(row) = mappingSHA256(topologyIndex, holdoutIndex);
    end
end
inventory = table(networkIndexColumn, holdoutIDColumn, topologyColumn, ...
    networkSeedColumn, mappingSeedColumn, nodeCountColumn, edgeCountColumn, ...
    generationAttemptColumn, highResponseScoreColumn, ...
    acceptedHighSwapColumn, adjacencyHashColumn, mappingHashColumn, ...
    'VariableNames', {'NetworkIndex','HoldoutID','Topology','NetworkSeed', ...
    'MappingSeed','NodeCount','EdgeCount','GenerationAttempts', ...
    'HighResponseScore','AcceptedHighSwaps','AdjacencySHA256', ...
    'MappingSHA256'});
writetable(inventory, inventoryFile);

fprintf('Input-only synthetic holdout generation complete.\n');
fprintf('Controller or cascade endpoints computed: 0\n');
fprintf('Networks generated: %d\n', rowCount);
fprintf('Output SHA-256: %s\n', localSHA256(outputFile));
fprintf('Inventory SHA-256: %s\n', localSHA256(inventoryFile));
end

function [adjacency, mapping] = generateNetworkAndMapping( ...
    topologyLabel, networkSeed, mappingSeed, configuration)

[adjacency, attemptCount] = generateTargetNetwork(topologyLabel, ...
    configuration.NodeCount, configuration.ERProbability, ...
    configuration.WSNeighborCount, configuration.WSRewiringProbability, ...
    configuration.BAEdgesPerNewNode, configuration.BAInitialCliqueSize, ...
    networkSeed);
nodeCount = size(adjacency, 1);
clusterCount = configuration.SourceClusterCount;
groupSize = nodeCount / clusterCount;
[routingMatrix, pairSource, pairTarget] = ...
    step21_cascade_utils('build_routing', adjacency);
baselineLoad = sum(routingMatrix, 2);
pairCount = numel(pairSource);
pairRowID = (1:pairCount).';
pairEndpointMatrix = sparse([pairRowID; pairRowID], ...
    [pairSource; pairTarget], ones(2 * pairCount, 1), pairCount, nodeCount);
rawEndpointResponse = routingMatrix * pairEndpointMatrix;
fixedTotalResponseOperator = rawEndpointResponse - ...
    (2 / nodeCount) .* baselineLoad * ones(1, nodeCount);
commonModeRatio = norm(fixedTotalResponseOperator * ones(nodeCount, 1)) / ...
    max(norm(fixedTotalResponseOperator, 'fro'), eps);
assert(commonModeRatio < 1.0e-10, ...
    'Fixed-total response retained a common mode.');

[~, singularValueMatrix, inputModes] = svd( ...
    fixedTotalResponseOperator, 'econ');
singularValues = diag(singularValueMatrix);
positiveModes = find(singularValues > max(singularValues) * 1.0e-10);
subspaceDimension = min([configuration.ResponseSubspaceDimension, ...
    nodeCount - 1, numel(positiveModes)]);
assert(subspaceDimension >= clusterCount - 1, ...
    'Too few positive routing-response modes.');
highIndices = positiveModes(1:subspaceDimension);
highModes = inputModes(:, highIndices);
highSingularValues = singularValues(highIndices);
weightedFeatures = bsxfun(@times, highModes, highSingularValues.');
normalizationEnergy = sum(highSingularValues .^ 2);

rng(mappingSeed, 'twister');
baseLabels = repelem((1:clusterCount).', groupSize);
randomLabels = zeros(nodeCount, configuration.RandomMappingReplicates);
randomScores = zeros(configuration.RandomMappingReplicates, 1);
for replicate = 1:configuration.RandomMappingReplicates
    randomLabels(:, replicate) = baseLabels(randperm(nodeCount).');
    randomScores(replicate) = calculateWeightedPartitionAlignment( ...
        randomLabels(:, replicate), highModes, highSingularValues, clusterCount);
end
for sample = 1:configuration.RandomPartitionSamples
    candidateLabels = baseLabels(randperm(nodeCount).');
    calculateWeightedPartitionAlignment(candidateLabels, highModes, ...
        highSingularValues, clusterCount);
end
[~, highestRandomIndex] = max(randomScores);
highInitialLabels = searchProjectionPartitionsWeighted(highModes, ...
    weightedFeatures, normalizationEnergy, clusterCount, ...
    configuration.ProjectionSearchDirections, true, mappingSeed + 101, ...
    randomLabels(:, highestRandomIndex));
[highLabels, highScore, highSwapCount] = ...
    greedyBalancedSwapOptimizationWeighted(highInitialLabels, ...
    weightedFeatures, normalizationEnergy, clusterCount, ...
    configuration.GreedySwapProposals, true, mappingSeed + 307);
verifyBalancedPartition(highLabels, clusterCount, groupSize);
assert(highScore + 1.0e-10 >= max(randomScores), ...
    'High-response mapping failed its ordering check.');

mapping = struct();
mapping.TargetGroupID = highLabels;
mapping.BaselineLoad = baselineLoad;
mapping.GenerationAttempts = attemptCount;
mapping.HighResponseScore = highScore;
mapping.AcceptedHighSwaps = highSwapCount;
end

function assignment = getStoredHighMapping(assignments, topologyIndex, ...
    realization, mappingIndex)
if ndims(assignments) >= 4
    assignment = assignments{topologyIndex, realization, mappingIndex, 1};
else
    assignment = assignments{topologyIndex, realization, mappingIndex};
end
assignment = double(assignment(:));
end

function [adjacency, attemptCount] = generateTargetNetwork( ...
    topologyLabel, nodeCount, erProbability, wsNeighborCount, wsBeta, ...
    baM, baCliqueSize, randomSeed)
rng(randomSeed, 'twister');
maximumAttempts = 10000;
for attemptCount = 1:maximumAttempts
    switch upper(topologyLabel)
        case 'ER'
            randomUpper = triu(rand(nodeCount) < erProbability, 1);
            adjacency = logical(randomUpper + randomUpper.');
        case 'WS'
            adjacency = generateWSNetwork(nodeCount, wsNeighborCount, wsBeta);
        case 'BA'
            adjacency = generateBANetwork(nodeCount, baM, baCliqueSize);
        otherwise
            error('Unknown topology label: %s', topologyLabel);
    end
    [~, componentCount] = connectedComponentLabels(adjacency);
    if componentCount == 1, return; end
end
error('Could not generate a connected %s network.', topologyLabel);
end

function adjacency = generateWSNetwork(nodeCount, neighborCount, beta)
assert(mod(neighborCount, 2) == 0 && neighborCount < nodeCount, ...
    'The WS neighbour count is invalid.');
halfNeighborCount = neighborCount / 2;
adjacency = false(nodeCount);
for sourceNode = 1:nodeCount
    for offset = 1:halfNeighborCount
        targetNode = mod(sourceNode - 1 + offset, nodeCount) + 1;
        adjacency(sourceNode, targetNode) = true;
        adjacency(targetNode, sourceNode) = true;
    end
end
for sourceNode = 1:nodeCount
    for offset = 1:halfNeighborCount
        originalTarget = mod(sourceNode - 1 + offset, nodeCount) + 1;
        if rand >= beta || ~adjacency(sourceNode, originalTarget), continue; end
        adjacency(sourceNode, originalTarget) = false;
        adjacency(originalTarget, sourceNode) = false;
        candidates = find(~adjacency(sourceNode, :));
        candidates(candidates == sourceNode | ...
            candidates == originalTarget) = [];
        if isempty(candidates)
            adjacency(sourceNode, originalTarget) = true;
            adjacency(originalTarget, sourceNode) = true;
            continue;
        end
        newTarget = candidates(randi(numel(candidates)));
        adjacency(sourceNode, newTarget) = true;
        adjacency(newTarget, sourceNode) = true;
    end
end
adjacency(1:(nodeCount + 1):end) = false;
end

function adjacency = generateBANetwork(nodeCount, edgesPerNode, cliqueSize)
assert(cliqueSize > edgesPerNode && cliqueSize <= nodeCount, ...
    'The BA initial clique is invalid.');
adjacency = false(nodeCount);
adjacency(1:cliqueSize, 1:cliqueSize) = ~eye(cliqueSize);
for newNode = (cliqueSize + 1):nodeCount
    existingNodeCount = newNode - 1;
    weights = sum(adjacency(1:existingNodeCount, 1:existingNodeCount), 2);
    selectedNodes = zeros(edgesPerNode, 1);
    availableWeights = double(weights);
    for edgeIndex = 1:edgesPerNode
        if sum(availableWeights) <= 0
            availableNodes = setdiff((1:existingNodeCount).', ...
                selectedNodes(1:(edgeIndex - 1)));
            selectedNode = availableNodes(randi(numel(availableNodes)));
        else
            cumulativeWeights = cumsum(availableWeights);
            randomDraw = rand * cumulativeWeights(end);
            selectedNode = find(cumulativeWeights >= randomDraw, 1, 'first');
        end
        selectedNodes(edgeIndex) = selectedNode;
        availableWeights(selectedNode) = 0;
    end
    adjacency(newNode, selectedNodes) = true;
    adjacency(selectedNodes, newNode) = true;
end
end

function alignment = calculateWeightedPartitionAlignment( ...
    labels, responseModes, singularValues, clusterCount)
weightedFeatures = bsxfun(@times, double(responseModes), ...
    double(singularValues(:)).');
alignment = calculateFeaturePartitionScore(labels, weightedFeatures, ...
    sum(double(singularValues(:)) .^ 2), clusterCount);
end

function score = calculateFeaturePartitionScore(labels, featureMatrix, ...
    normalizationEnergy, clusterCount)
labels = labels(:);
nodeCount = numel(labels);
groupSize = nodeCount / clusterCount;
groupSums = zeros(clusterCount, size(featureMatrix, 2));
uniqueLabels = unique(labels, 'sorted');
assert(numel(uniqueLabels) == clusterCount, ...
    'Partition cluster count changed.');
for clusterIndex = 1:clusterCount
    mask = labels == uniqueLabels(clusterIndex);
    assert(sum(mask) == groupSize, 'Partition is not balanced.');
    groupSums(clusterIndex, :) = sum(featureMatrix(mask, :), 1);
end
commonDirection = ones(nodeCount, 1) / sqrt(nodeCount);
commonEnergy = norm(featureMatrix.' * commonDirection) ^ 2;
capturedEnergy = sum(groupSums(:) .^ 2) / groupSize - commonEnergy;
score = min(max(real(capturedEnergy / normalizationEnergy), 0), 1);
end

function bestLabels = searchProjectionPartitionsWeighted( ...
    projectionModes, scoringFeatures, scoringNormalization, ...
    clusterCount, directionCount, maximizeScore, randomSeed, baselineLabels)
rng(randomSeed, 'twister');
bestLabels = baselineLabels(:);
bestScore = calculateFeaturePartitionScore(bestLabels, scoringFeatures, ...
    scoringNormalization, clusterCount);
candidateDirections = [eye(size(projectionModes, 2)), ...
    randn(size(projectionModes, 2), directionCount)];
candidateDirections = candidateDirections ./ ...
    max(vecnorm(candidateDirections, 2, 1), eps);
for directionIndex = 1:size(candidateDirections, 2)
    projection = projectionModes * candidateDirections(:, directionIndex);
    candidateLabels = balancedLabelsFromProjection(projection, clusterCount);
    candidateScore = calculateFeaturePartitionScore(candidateLabels, ...
        scoringFeatures, scoringNormalization, clusterCount);
    if (maximizeScore && candidateScore > bestScore) || ...
            (~maximizeScore && candidateScore < bestScore)
        bestScore = candidateScore;
        bestLabels = candidateLabels;
    end
end
end

function labels = balancedLabelsFromProjection(projection, clusterCount)
nodeCount = numel(projection);
groupSize = nodeCount / clusterCount;
[~, sortedNodeID] = sort(projection, 'ascend');
labels = zeros(nodeCount, 1);
labels(sortedNodeID) = repelem((1:clusterCount).', groupSize);
end

function [optimizedLabels, optimizedScore, acceptedSwaps] = ...
    greedyBalancedSwapOptimizationWeighted(initialLabels, featureMatrix, ...
    normalizationEnergy, clusterCount, proposalCount, maximizeScore, randomSeed)
rng(randomSeed, 'twister');
optimizedLabels = initialLabels(:);
nodeCount = numel(optimizedLabels);
groupSize = nodeCount / clusterCount;
groupSums = zeros(clusterCount, size(featureMatrix, 2));
for clusterIndex = 1:clusterCount
    groupSums(clusterIndex, :) = sum( ...
        featureMatrix(optimizedLabels == clusterIndex, :), 1);
end
commonDirection = ones(nodeCount, 1) / sqrt(nodeCount);
commonEnergy = norm(featureMatrix.' * commonDirection) ^ 2;
optimizedScore = (sum(groupSums(:) .^ 2) / groupSize - commonEnergy) / ...
    normalizationEnergy;
acceptedSwaps = 0;
for proposalIndex = 1:proposalCount
    firstNode = randi(nodeCount);
    secondNode = randi(nodeCount);
    if optimizedLabels(firstNode) == optimizedLabels(secondNode), continue; end
    firstCluster = optimizedLabels(firstNode);
    secondCluster = optimizedLabels(secondNode);
    oldEnergy = sum(groupSums(firstCluster, :) .^ 2) + ...
        sum(groupSums(secondCluster, :) .^ 2);
    newFirst = groupSums(firstCluster, :) - featureMatrix(firstNode, :) + ...
        featureMatrix(secondNode, :);
    newSecond = groupSums(secondCluster, :) - featureMatrix(secondNode, :) + ...
        featureMatrix(firstNode, :);
    newEnergy = sum(newFirst .^ 2) + sum(newSecond .^ 2);
    candidateScore = optimizedScore + (newEnergy - oldEnergy) / ...
        (groupSize * normalizationEnergy);
    if (maximizeScore && candidateScore > optimizedScore) || ...
            (~maximizeScore && candidateScore < optimizedScore)
        optimizedLabels([firstNode secondNode]) = ...
            optimizedLabels([secondNode firstNode]);
        groupSums(firstCluster, :) = newFirst;
        groupSums(secondCluster, :) = newSecond;
        optimizedScore = candidateScore;
        acceptedSwaps = acceptedSwaps + 1;
    end
end
optimizedScore = calculateFeaturePartitionScore(optimizedLabels, ...
    featureMatrix, normalizationEnergy, clusterCount);
end

function verifyBalancedPartition(labels, clusterCount, groupSize)
counts = arrayfun(@(label) sum(labels(:) == label), (1:clusterCount).');
assert(all(counts == groupSize), ...
    'Target partition is not exactly balanced.');
end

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

function digest = canonicalArraySHA256(value)
value = value(:);
if islogical(value)
    payload = uint8(value);
elseif isa(value, 'uint8')
    payload = value;
else
    error('Canonical hash supports logical and uint8 arrays only.');
end
temporaryFile = [tempname '.bin'];
fileID = fopen(temporaryFile, 'w');
assert(fileID >= 0, 'Could not create the canonical-hash temporary file.');
cleanupFile = onCleanup(@() localDeleteIfPresent(temporaryFile));
cleanupHandle = onCleanup(@() fclose(fileID));
written = fwrite(fileID, payload, 'uint8');
assert(written == numel(payload), 'Canonical-hash payload was truncated.');
clear cleanupHandle;
digest = string(localSHA256(temporaryFile));
clear cleanupFile;
localDeleteIfPresent(temporaryFile);
end

function localDeleteIfPresent(filePath)
if isfile(filePath), delete(filePath); end
end

function digest = localSHA256(filePath)
assert(isfile(filePath), 'Missing required file: %s', filePath);
[status, commandOutput] = system(sprintf( ...
    'certutil -hashfile "%s" SHA256', filePath));
assert(status == 0, 'SHA-256 generation failed for %s.', filePath);
hashTokens = regexp(commandOutput, ...
    '(?i)(?<![0-9a-f])[0-9a-f]{64}(?![0-9a-f])', 'match');
assert(isscalar(hashTokens), 'SHA-256 output was not uniquely parseable.');
digest = upper(hashTokens{1});
end

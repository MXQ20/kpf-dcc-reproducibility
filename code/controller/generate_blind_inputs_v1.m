%% Generate and validate never-opened Hénon R11--R12 blind inputs.
% This stage creates topology and source-to-target mapping inputs only. It
% does not call the KPF controller and does not calculate controller outcomes.

clear;
clc;

scriptDirectory = fileparts(mfilename('fullpath'));
packageRoot = fileparts(fileparts(scriptDirectory));
inputDirectory = fullfile(packageRoot, 'data', 'inputs');
referenceStep19File = fullfile(inputDirectory, ...
    'Step19_multinode_trigger_postforcing_causal_test.mat');
step18File = fullfile(inputDirectory, ...
    'Step18_five_signal_source_ablation_cascade.mat');
outputFile = fullfile(packageRoot, 'tests', 'output', ...
    'henon_blind_networks_r11_r12.mat');
assert(isfile(referenceStep19File) && isfile(step18File), ...
    'Frozen reference inputs are missing.');
outputDirectory = fileparts(outputFile);
if ~isfolder(outputDirectory), mkdir(outputDirectory); end
assert(~isfile(outputFile), ...
    'Generated test input already exists; choose a clean tests/output directory.');

reference = load(referenceStep19File, 'topologyLabels', ...
    'networkAdjacency', 'targetClusterAssignments', 'snapshotIndices', ...
    'snapshotClusterPermutation');
step18 = load(step18File, 'analysisConfiguration');
topologyLabels = cellstr(string(reference.topologyLabels(:)));
assert(isequal(topologyLabels(:), {'ER'; 'WS'; 'BA'}), ...
    'Topology order changed.');
highResponseMappingIndex = double( ...
    step18.analysisConfiguration.HighResponseMappingIndex);
assert(highResponseMappingIndex == 1, ...
    'The frozen high-response mapping index changed.');

configuration = struct();
configuration.Protocol = 'henon-step24at-current-od-blind-input-v1';
configuration.EvidenceRole = 'BLIND_INPUT_ONLY';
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
configuration.NetworkSeedBase = 20260802;
configuration.MappingSeedBase = 20261700;
configuration.ValidationRealizations = [1 10];
configuration.BlindRealizations = [11 12];
configuration.SelectedSnapshotPosition = 66;
configuration.ControllerExecuted = false;

validationAdjacencyMismatch = 0;
validationMappingMismatch = 0;
for topologyIndex = 1:numel(topologyLabels)
    for realization = configuration.ValidationRealizations
        [adjacency, mapping] = generateNetworkAndMapping( ...
            topologyLabels{topologyIndex}, topologyIndex, realization, ...
            configuration);
        storedAdjacency = logical(reference.networkAdjacency{ ...
            topologyIndex, realization});
        storedMapping = getStoredHighMapping( ...
            reference.targetClusterAssignments, topologyIndex, ...
            realization, highResponseMappingIndex);
        validationAdjacencyMismatch = validationAdjacencyMismatch + ...
            nnz(xor(adjacency, storedAdjacency));
        validationMappingMismatch = validationMappingMismatch + ...
            nnz(mapping.TargetGroupID(:) ~= storedMapping(:));
    end
end
assert(validationAdjacencyMismatch == 0, ...
    'Network generator did not reproduce frozen R01/R10 adjacency.');
assert(validationMappingMismatch == 0, ...
    'Mapping generator did not reproduce frozen R01/R10 assignments.');

blindRealizations = configuration.BlindRealizations;
blindNetworkAdjacency = cell(numel(topologyLabels), ...
    numel(blindRealizations));
blindTargetClusterAssignments = cell(numel(topologyLabels), ...
    numel(blindRealizations));
blindNetworkInitialLoad = cell(numel(topologyLabels), ...
    numel(blindRealizations));
generationAttempts = zeros(numel(topologyLabels), ...
    numel(blindRealizations));
highResponseScores = zeros(numel(topologyLabels), ...
    numel(blindRealizations));
acceptedHighSwaps = zeros(numel(topologyLabels), ...
    numel(blindRealizations));

for topologyIndex = 1:numel(topologyLabels)
    for blindPosition = 1:numel(blindRealizations)
        realization = blindRealizations(blindPosition);
        [adjacency, mapping] = generateNetworkAndMapping( ...
            topologyLabels{topologyIndex}, topologyIndex, realization, ...
            configuration);
        blindNetworkAdjacency{topologyIndex, blindPosition} = adjacency;
        blindTargetClusterAssignments{topologyIndex, blindPosition} = ...
            mapping.TargetGroupID;
        blindNetworkInitialLoad{topologyIndex, blindPosition} = ...
            mapping.BaselineLoad;
        generationAttempts(topologyIndex, blindPosition) = ...
            mapping.GenerationAttempts;
        highResponseScores(topologyIndex, blindPosition) = ...
            mapping.HighResponseScore;
        acceptedHighSwaps(topologyIndex, blindPosition) = ...
            mapping.AcceptedHighSwaps;
    end
end

snapshotIndices = double(reference.snapshotIndices(:).');
snapshotClusterPermutation = ...
    double(reference.snapshotClusterPermutation);
assert(configuration.SelectedSnapshotPosition <= numel(snapshotIndices), ...
    'Selected snapshot position is absent.');
assert(all(cellfun(@(x) isequal(size(x), [100 100]), ...
    blindNetworkAdjacency), 'all'), 'A blind adjacency has invalid size.');
assert(all(cellfun(@(x) isequal(sort(accumarray(x(:), 1)), ...
    25 .* ones(4, 1)), blindTargetClusterAssignments), 'all'), ...
    'A blind mapping is not a balanced 25/25/25/25 partition.');

lineage = struct();
lineage.ReferenceStep19SHA256 = localSHA256(referenceStep19File);
lineage.Step18SHA256 = localSHA256(step18File);
lineage.GeneratorSHA256 = localSHA256([mfilename('fullpath') '.m']);
lineage.R01R10AdjacencyMismatch = validationAdjacencyMismatch;
lineage.R01R10MappingMismatch = validationMappingMismatch;
lineage.ValidationPass = validationAdjacencyMismatch == 0 && ...
    validationMappingMismatch == 0;

save(outputFile, 'configuration', 'lineage', 'topologyLabels', ...
    'blindRealizations', 'snapshotIndices', ...
    'snapshotClusterPermutation', 'blindNetworkAdjacency', ...
    'blindTargetClusterAssignments', 'blindNetworkInitialLoad', ...
    'generationAttempts', 'highResponseScores', 'acceptedHighSwaps', ...
    '-v7.3');

fprintf('Blind input generation complete.\n');
fprintf('R01/R10 adjacency mismatch: %d\n', validationAdjacencyMismatch);
fprintf('R01/R10 mapping mismatch: %d\n', validationMappingMismatch);
fprintf('Output SHA-256: %s\n', localSHA256(outputFile));

function [adjacency, mapping] = generateNetworkAndMapping( ...
    topologyLabel, topologyIndex, realization, configuration)

    networkSeed = configuration.NetworkSeedBase + ...
        (topologyIndex - 1) * 10000 + realization - 1;
    mappingSeed = configuration.MappingSeedBase + ...
        (topologyIndex - 1) * 10000 + realization - 1;
    [adjacency, attemptCount] = generateTargetNetwork( ...
        topologyLabel, configuration.NodeCount, ...
        configuration.ERProbability, configuration.WSNeighborCount, ...
        configuration.WSRewiringProbability, ...
        configuration.BAEdgesPerNewNode, ...
        configuration.BAInitialCliqueSize, networkSeed);

    nodeCount = size(adjacency, 1);
    clusterCount = configuration.SourceClusterCount;
    groupSize = nodeCount / clusterCount;
    [routingMatrix, pairSource, pairTarget] = ...
        step21_cascade_utils('build_routing', adjacency);
    baselineLoad = sum(routingMatrix, 2);
    pairCount = numel(pairSource);
    pairRowID = (1:pairCount).';
    pairEndpointMatrix = sparse([pairRowID; pairRowID], ...
        [pairSource; pairTarget], ones(2 * pairCount, 1), ...
        pairCount, nodeCount);
    rawEndpointResponse = routingMatrix * pairEndpointMatrix;
    fixedTotalResponseOperator = rawEndpointResponse - ...
        (2 / nodeCount) .* baselineLoad * ones(1, nodeCount);
    commonModeRatio = norm(fixedTotalResponseOperator * ...
        ones(nodeCount, 1)) / max(norm( ...
        fixedTotalResponseOperator, 'fro'), eps);
    assert(commonModeRatio < 1.0e-10, ...
        'Fixed-total response retained a common mode.');

    [~, singularValueMatrix, inputModes] = svd( ...
        fixedTotalResponseOperator, 'econ');
    singularValues = diag(singularValueMatrix);
    positiveModes = find(singularValues > ...
        max(singularValues) * 1.0e-10);
    subspaceDimension = min([configuration.ResponseSubspaceDimension, ...
        nodeCount - 1, numel(positiveModes)]);
    assert(subspaceDimension >= clusterCount - 1, ...
        'Too few positive routing-response modes.');
    highIndices = positiveModes(1:subspaceDimension);
    highModes = inputModes(:, highIndices);
    highSingularValues = singularValues(highIndices);
    weightedFeatures = bsxfun(@times, highModes, ...
        highSingularValues.');
    normalizationEnergy = sum(highSingularValues .^ 2);

    rng(mappingSeed, 'twister');
    baseLabels = repelem((1:clusterCount).', groupSize);
    randomLabels = zeros(nodeCount, ...
        configuration.RandomMappingReplicates);
    randomScores = zeros(configuration.RandomMappingReplicates, 1);
    for replicate = 1:configuration.RandomMappingReplicates
        randomLabels(:, replicate) = baseLabels(randperm(nodeCount).');
        randomScores(replicate) = calculateWeightedPartitionAlignment( ...
            randomLabels(:, replicate), highModes, ...
            highSingularValues, clusterCount);
    end
    for sample = 1:configuration.RandomPartitionSamples
        candidateLabels = baseLabels(randperm(nodeCount).');
        calculateWeightedPartitionAlignment(candidateLabels, highModes, ...
            highSingularValues, clusterCount);
    end
    [~, highestRandomIndex] = max(randomScores);
    highInitialLabels = searchProjectionPartitionsWeighted( ...
        highModes, weightedFeatures, normalizationEnergy, clusterCount, ...
        configuration.ProjectionSearchDirections, true, ...
        mappingSeed + 101, randomLabels(:, highestRandomIndex));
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
        assignment = assignments{topologyIndex, realization, ...
            mappingIndex, 1};
    else
        assignment = assignments{topologyIndex, realization, mappingIndex};
    end
    assignment = double(assignment(:));
end

function [adjacency, attemptCount] = generateTargetNetwork( ...
    topologyLabel, nodeCount, erProbability, wsNeighborCount, ...
    wsBeta, baM, baCliqueSize, randomSeed)

    rng(randomSeed, 'twister');
    maximumAttempts = 10000;
    for attemptCount = 1:maximumAttempts
        switch upper(topologyLabel)
            case 'ER'
                randomUpper = triu(rand(nodeCount) < erProbability, 1);
                adjacency = logical(randomUpper + randomUpper.');
            case 'WS'
                adjacency = generateWSNetwork( ...
                    nodeCount, wsNeighborCount, wsBeta);
            case 'BA'
                adjacency = generateBANetwork( ...
                    nodeCount, baM, baCliqueSize);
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
            if rand >= beta || ~adjacency(sourceNode, originalTarget)
                continue;
            end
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
        weights = sum(adjacency(1:existingNodeCount, ...
            1:existingNodeCount), 2);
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
                selectedNode = find(cumulativeWeights >= randomDraw, ...
                    1, 'first');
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
    clusterCount, directionCount, maximizeScore, randomSeed, ...
    baselineLabels)
    rng(randomSeed, 'twister');
    bestLabels = baselineLabels(:);
    bestScore = calculateFeaturePartitionScore(bestLabels, ...
        scoringFeatures, scoringNormalization, clusterCount);
    candidateDirections = [eye(size(projectionModes, 2)), ...
        randn(size(projectionModes, 2), directionCount)];
    candidateDirections = candidateDirections ./ ...
        max(vecnorm(candidateDirections, 2, 1), eps);
    for directionIndex = 1:size(candidateDirections, 2)
        projection = projectionModes * ...
            candidateDirections(:, directionIndex);
        candidateLabels = balancedLabelsFromProjection( ...
            projection, clusterCount);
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
    normalizationEnergy, clusterCount, proposalCount, maximizeScore, ...
    randomSeed)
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
    optimizedScore = (sum(groupSums(:) .^ 2) / groupSize - ...
        commonEnergy) / normalizationEnergy;
    acceptedSwaps = 0;
    for proposalIndex = 1:proposalCount
        firstNode = randi(nodeCount);
        secondNode = randi(nodeCount);
        if optimizedLabels(firstNode) == optimizedLabels(secondNode)
            continue;
        end
        firstCluster = optimizedLabels(firstNode);
        secondCluster = optimizedLabels(secondNode);
        oldEnergy = sum(groupSums(firstCluster, :) .^ 2) + ...
            sum(groupSums(secondCluster, :) .^ 2);
        newFirst = groupSums(firstCluster, :) - ...
            featureMatrix(firstNode, :) + featureMatrix(secondNode, :);
        newSecond = groupSums(secondCluster, :) - ...
            featureMatrix(secondNode, :) + featureMatrix(firstNode, :);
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
    counts = arrayfun(@(label) sum(labels(:) == label), ...
        (1:clusterCount).');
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

function digest = localSHA256(filePath)
    assert(isfile(filePath), 'Missing required file: %s', filePath);
    [status, commandOutput] = system(sprintf( ...
        'certutil -hashfile "%s" SHA256', filePath));
    assert(status == 0, 'SHA-256 generation failed for %s.', filePath);
    hashTokens = regexp(commandOutput, ...
        '(?i)(?<![0-9a-f])[0-9a-f]{64}(?![0-9a-f])', 'match');
    assert(isscalar(hashTokens), ...
        'SHA-256 output was not uniquely parseable.');
    digest = upper(hashTokens{1});
end

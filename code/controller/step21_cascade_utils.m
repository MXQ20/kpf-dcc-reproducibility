function varargout = step21_cascade_utils(action, varargin)
%STEP21_CASCADE_UTILS Shared deterministic utilities for Step 21.
%   This dispatcher keeps the Step-19 routing/cascade implementation in a
%   single auditable file for the causal and closed-loop Step-21 stages.

    switch lower(string(action))
        case "get_assignment"
            varargout{1} = getHighResponseAssignment(varargin{:});
        case "map_signals"
            varargout{1} = mapSourceSignalsToTargetGroups(varargin{:});
        case "build_demand"
            [varargout{1:nargout}] = buildFixedTotalDemand(varargin{:});
        case "build_routing"
            [varargout{1:nargout}] = buildRoutingInfluenceMatrix(varargin{:});
        case "state_load"
            [varargout{1:nargout}] = stateLoadAndService(varargin{:});
        case "clock_state"
            varargout{1} = estimateClockState(varargin{:});
        case "pulsed_cascade"
            varargout{1} = runPulsedCascade(varargin{:});
        case "network_inference"
            [varargout{1:nargout}] = networkInference(varargin{:});
        otherwise
            error('Unknown Step-21 utility action: %s', string(action));
    end
end

function assignment = getHighResponseAssignment(assignments, ...
    topologyIndex, realizationIndex, mappingIndex)
    if ndims(assignments) >= 4
        assignment = assignments{topologyIndex, realizationIndex, ...
            mappingIndex, 1};
    else
        assignment = assignments{topologyIndex, realizationIndex, ...
            mappingIndex};
    end
end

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
            'Source and target cluster sizes differ.');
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

function [demandPairVector, demandMatrix] = buildFixedTotalDemand( ...
    nodeSignal, eta, pairSource, pairTarget, pairCount, ...
    forwardLinearIndex, reverseLinearIndex, nodeCount)
    nodeDemandMultiplier = 1 + eta .* nodeSignal(:);
    assert(all(nodeDemandMultiplier > 0), ...
        'A node-demand multiplier became nonpositive.');
    demandPairVector = nodeDemandMultiplier(pairSource) .* ...
        nodeDemandMultiplier(pairTarget);
    demandPairVector = demandPairVector .* ...
        (pairCount ./ sum(demandPairVector));
    assert(abs(sum(demandPairVector) - pairCount) < 1.0e-8, ...
        'Fixed-total OD normalization failed.');
    demandMatrix = zeros(nodeCount);
    demandMatrix(forwardLinearIndex) = demandPairVector;
    demandMatrix(reverseLinearIndex) = demandPairVector;
end

function [routingMatrix, pairSource, pairTarget] = ...
    buildRoutingInfluenceMatrix(adjacency)
    nodeCount = size(adjacency, 1);
    pairCount = nodeCount * (nodeCount - 1) / 2;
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
    for currentPairIndex = 1:pairCount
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

function [currentLoad, componentCount, largestComponentSize, ...
    servedDemand] = stateLoadAndService(adjacency, demandMatrix, activeMask)
    nodeCount = size(adjacency, 1);
    activeMask = logical(activeMask(:));
    activeNodeID = find(activeMask);
    currentLoad = zeros(nodeCount, 1);
    if isempty(activeNodeID)
        componentCount = 0;
        largestComponentSize = 0;
        servedDemand = 0;
        return;
    end
    [activeLoad, componentCount, largestComponentSize, servedDemand] = ...
        weightedTransitLoadAndService( ...
        adjacency(activeNodeID, activeNodeID), ...
        demandMatrix(activeNodeID, activeNodeID));
    currentLoad(activeNodeID) = activeLoad;
end

function state = estimateClockState(referenceLoad, currentLoad, capacity, ...
    activeMask, riskFloor, horizonRounds, windowRounds, tolerance)
    nodeCount = numel(capacity);
    referenceLoad = double(referenceLoad(:));
    currentLoad = double(currentLoad(:));
    capacity = double(capacity(:));
    activeMask = logical(activeMask(:));
    referenceRatio = referenceLoad ./ max(capacity, eps);
    currentRatio = currentLoad ./ max(capacity, eps);
    velocity = max(currentRatio - referenceRatio, 0);
    overloaded = activeMask & currentLoad > ...
        capacity + tolerance .* max(capacity, 1);
    timeToThreshold = inf(nodeCount, 1);
    timeToThreshold(overloaded) = 0;
    rising = activeMask & ~overloaded & velocity > tolerance;
    timeToThreshold(rising) = max(0, 1 - currentRatio(rising)) ./ ...
        velocity(rising);
    atRiskMask = activeMask & currentRatio >= riskFloor & ...
        isfinite(timeToThreshold) & ...
        timeToThreshold <= horizonRounds + tolerance;
    [maximumClusterSize, densestMask] = densestClockWindow( ...
        timeToThreshold, atRiskMask, windowRounds, tolerance);
    state = struct();
    state.Q = max(maximumClusterSize - 1, 0) ./ max(nodeCount - 1, 1);
    state.MaximumClusterSize = maximumClusterSize;
    state.AtRiskMask = atRiskMask;
    state.DensestWindowMask = densestMask;
    state.TimeToThreshold = timeToThreshold;
    state.CurrentLoadRatio = currentRatio;
    state.ReferenceLoadRatio = referenceRatio;
    state.Velocity = velocity;
    state.OverloadedMask = overloaded;
end

function [maximumCount, densestMask] = densestClockWindow( ...
    timeToThreshold, atRiskMask, windowWidth, tolerance)
    nodeCount = numel(timeToThreshold);
    densestMask = false(nodeCount, 1);
    nodeIDs = find(atRiskMask);
    if isempty(nodeIDs)
        maximumCount = 0;
        return;
    end
    [sortedTimes, order] = sort(timeToThreshold(nodeIDs));
    sortedNodeIDs = nodeIDs(order);
    leftIndex = 1;
    maximumCount = 1;
    bestLeft = 1;
    bestRight = 1;
    for rightIndex = 1:numel(sortedTimes)
        while sortedTimes(rightIndex) - sortedTimes(leftIndex) > ...
                windowWidth + tolerance
            leftIndex = leftIndex + 1;
        end
        currentCount = rightIndex - leftIndex + 1;
        if currentCount > maximumCount
            maximumCount = currentCount;
            bestLeft = leftIndex;
            bestRight = rightIndex;
        end
    end
    densestMask(sortedNodeIDs(bestLeft:bestRight)) = true;
end

function result = runPulsedCascade(adjacency, demandMatrix, capacity, ...
    initialFailureMask, capacityPulse, originalTotalDemand, tolerance)
    nodeCount = numel(capacity);
    capacity = double(capacity(:));
    capacityPulse = double(capacityPulse(:));
    assert(numel(capacityPulse) == nodeCount && ...
        all(capacity + capacityPulse >= 0), ...
        'A capacity pulse is invalid.');
    activeMask = ~logical(initialFailureMask(:));
    finalFailureMask = logical(initialFailureMask(:));
    firstPostTriggerFailureCount = 0;
    postTriggerRoundCount = 0;
    stageIndex = 0;
    while true
        stageIndex = stageIndex + 1;
        [currentLoad, ~, largestComponentSize, servedDemand] = ...
            stateLoadAndService(adjacency, demandMatrix, activeMask);
        if stageIndex == 1
            stageCapacity = capacity + capacityPulse;
        else
            stageCapacity = capacity;
        end
        capacityThreshold = stageCapacity + tolerance .* ...
            max(stageCapacity, 1);
        newlyFailedMask = activeMask & currentLoad > capacityThreshold;
        if ~any(newlyFailedMask), break; end
        postTriggerRoundCount = postTriggerRoundCount + 1;
        if stageIndex == 1
            firstPostTriggerFailureCount = sum(newlyFailedMask);
        end
        finalFailureMask(newlyFailedMask) = true;
        activeMask(newlyFailedMask) = false;
        assert(postTriggerRoundCount <= nodeCount, ...
            'The pulsed cascade exceeded the node count.');
    end
    result = struct();
    result.TotalFailureCount = sum(finalFailureMask);
    result.FirstPostTriggerFailureCount = firstPostTriggerFailureCount;
    result.PostTriggerRoundCount = postTriggerRoundCount;
    result.FinalLargestComponentFraction = ...
        largestComponentSize ./ nodeCount;
    result.FinalServedDemandFraction = ...
        servedDemand ./ originalTotalDemand;
    result.FinalFailureMask = finalFailureMask;
end

function [meanValue, confidenceInterval, signP, positiveCount, ...
    zeroCount, negativeCount] = networkInference(values, strata, ...
    bootstrapRepeats, randomSeed)
    values = double(values(:));
    strata = double(strata(:));
    valid = isfinite(values) & isfinite(strata);
    values = values(valid);
    strata = strata(valid);
    assert(~isempty(values), 'A network inference has no valid values.');
    meanValue = mean(values);
    confidenceInterval = stratifiedBootstrapMeanCI(values, strata, ...
        bootstrapRepeats, randomSeed);
    comparisonTolerance = 1.0e-14;
    positiveCount = sum(values > comparisonTolerance);
    zeroCount = sum(abs(values) <= comparisonTolerance);
    negativeCount = sum(values < -comparisonTolerance);
    signP = exactBinomialSignP(positiveCount, negativeCount);
end

function confidenceInterval = stratifiedBootstrapMeanCI(values, strata, ...
    bootstrapRepeats, randomSeed)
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

function pValue = exactBinomialSignP(positiveCount, negativeCount)
    nonzeroCount = positiveCount + negativeCount;
    if nonzeroCount == 0
        pValue = 1;
        return;
    end
    smallerCount = min(positiveCount, negativeCount);
    lowerTail = 0;
    for count = 0:smallerCount
        lowerTail = lowerTail + nchoosek(nonzeroCount, count) .* ...
            (0.5 .^ nonzeroCount);
    end
    pValue = min(1, 2 .* lowerTail);
end

function percentileValue = simplePercentile(values, percentage)
    values = sort(double(values(:)));
    position = 1 + (numel(values) - 1) .* percentage ./ 100;
    lowerIndex = floor(position);
    upperIndex = ceil(position);
    if lowerIndex == upperIndex
        percentileValue = values(lowerIndex);
    else
        fraction = position - lowerIndex;
        percentileValue = values(lowerIndex) .* (1 - fraction) + ...
            values(upperIndex) .* fraction;
    end
end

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
            currentNeighbors = find(adjacency(currentNode, :));
            for neighborIndex = 1:numel(currentNeighbors)
                nextNode = currentNeighbors(neighborIndex);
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

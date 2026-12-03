function [result, audit, projectionAudit] = henon_step24at_end_to_end_ablation_core(policyType, adjacency, ...
    physicalDistances, baseDemandMatrices, forcingIndex, ...
    intactRoutingMatrix, forwardLinearIndex, capacity, ...
    initialFailureMask, originalTotalDemand, totalBudget, ...
    maximumDecisionSlots, maximumDonorFraction, candidateCount, ...
    riskFloor, horizonRounds, windowRounds, targetGroupID, ...
    bundleLookup, bundleCount, matchedRandomCandidateSequence, ...
    tolerance, strictRiskTolerance, psdTolerance, adaptiveState, oracleMode, ...
    capacityGroupNodeCount, capacityGroupPhaseStride, damageModes, ...
    triggerDemand, neutralDemand, preinitialBudgetFractions, viewMask, ...
    functionalCurrentOnly, candidateCurrentOnly, diagnosticFeaturePermutation)
    if nargin < 26 || isempty(oracleMode)
        oracleMode = false;
    end
    if nargin < 27 || isempty(capacityGroupNodeCount)
        capacityGroupNodeCount = 6;
    end
    if nargin < 28 || isempty(capacityGroupPhaseStride)
        capacityGroupPhaseStride = 2;
    end
    if nargin < 29 || isempty(damageModes)
        damageModes = zeros(numel(capacity), 0);
    end
    if nargin < 30, triggerDemand = []; end
    if nargin < 31, neutralDemand = []; end
    if nargin < 32 || isempty(preinitialBudgetFractions)
        preinitialBudgetFractions = [0.25, 0.50, 0.75, 1.00];
    end
    if nargin < 33 || isempty(viewMask)
        viewMask = [true, true, true];
    end
    viewMask = logical(viewMask(:).');
    assert(numel(viewMask) == 3, ...
        'viewMask must contain exactly [K P F].');
    projectionAudit = initializeProjectionAudit(viewMask);
    if nargin < 34 || isempty(functionalCurrentOnly)
        functionalCurrentOnly = false;
    end
    if nargin < 35 || isempty(candidateCurrentOnly)
        candidateCurrentOnly = false;
    end
    functionalCurrentOnly = logical(functionalCurrentOnly);
    candidateCurrentOnly = logical(candidateCurrentOnly);
    assert(policyType == 18, ...
        'The current-OD correction is validated only for final policyType 18.');
    assert(isscalar(functionalCurrentOnly) && ...
        isscalar(candidateCurrentOnly), ...
        'The current-OD information flags must be scalar logical values.');
    nodeCount = numel(capacity);
    if nargin < 36 || isempty(diagnosticFeaturePermutation)
        diagnosticFeaturePermutation = (1:nodeCount).';
    end
    diagnosticFeaturePermutation = double(diagnosticFeaturePermutation(:));
    assert(isequal(sort(diagnosticFeaturePermutation), (1:nodeCount).'), ...
        'diagnosticFeaturePermutation must permute all node indices.');
    audit = emptyRollingAudit();
    capacityState = double(capacity(:));
    effectiveInitialFailureMask = logical(initialFailureMask(:));
    preinitialShieldCandidateID = 0;
    preinitialShieldBudget = 0.0;
    preinitialShieldApplied = false;
    preinitialCertifiedFailure = NaN;
    preinitialCertifiedService = NaN;
    if policyType == 18
        assert(isequal(size(triggerDemand), size(adjacency)) && ...
            isequal(size(neutralDemand), size(adjacency)), ...
            'The Step24AS pre-initial information set is incomplete.');
        if viewMask(2)
            [graphDensity, connectedTripleCount, globalTransitivity, ...
                erNullUpper, randomLike] = ...
                randomGraphSpatialCoherence(adjacency);
            projectionAudit.PFeatureReadCount = ...
                projectionAudit.PFeatureReadCount + 1;
        else
            graphDensity = 0;
            connectedTripleCount = 0;
            globalTransitivity = 0;
            erNullUpper = 0;
            randomLike = false;
        end
        if randomLike
            [repeatDensity, repeatTripleCount, repeatTransitivity, ...
                repeatERNullUpper, repeatRandomLike] = ...
                randomGraphSpatialCoherence(adjacency);
            audit.TopologyCoherenceEvaluationCount = 1;
            audit.RandomLikeEvaluationCount = 1;
            audit.TopologyCoherenceReproducibilityMismatchCount = double( ...
                abs(graphDensity - repeatDensity) > tolerance || ...
                connectedTripleCount ~= repeatTripleCount || ...
                abs(globalTransitivity - repeatTransitivity) > tolerance || ...
                abs(erNullUpper - repeatERNullUpper) > tolerance || ...
                randomLike ~= repeatRandomLike);
            audit.RandomLikePreinitialAbstentionCount = 1;
        else
            if all(viewMask)
                [trialCapacity, preinitialShieldCandidateID, ...
                    preinitialCertifiedFailure, preinitialCertifiedService, ...
                    preinitialShieldBudget, preinitialShieldApplied, ...
                    preinitialAudit] = selectPreinitialImpactShield(adjacency, ...
                    physicalDistances, double(triggerDemand), ...
                    double(neutralDemand), intactRoutingMatrix, ...
                    forwardLinearIndex, capacityState, originalTotalDemand, ...
                    totalBudget, preinitialBudgetFractions, ...
                    capacityGroupNodeCount, targetGroupID, bundleLookup, ...
                    bundleCount, riskFloor, horizonRounds, windowRounds, ...
                    tolerance, strictRiskTolerance, psdTolerance, viewMask, ...
                    diagnosticFeaturePermutation);
            else
                [trialCapacity, preinitialShieldCandidateID, ...
                    preinitialCertifiedFailure, preinitialCertifiedService, ...
                    preinitialShieldBudget, preinitialShieldApplied, ...
                    preinitialAudit, preinitialProjectionAudit] = ...
                    selectPreinitialImpactShield(adjacency, ...
                    physicalDistances, double(triggerDemand), ...
                    double(neutralDemand), intactRoutingMatrix, ...
                    forwardLinearIndex, capacityState, originalTotalDemand, ...
                    totalBudget, preinitialBudgetFractions, ...
                    capacityGroupNodeCount, targetGroupID, bundleLookup, ...
                    bundleCount, riskFloor, horizonRounds, windowRounds, ...
                    tolerance, strictRiskTolerance, psdTolerance, viewMask, ...
                    diagnosticFeaturePermutation);
                projectionAudit = mergeProjectionAudit( ...
                    projectionAudit, preinitialProjectionAudit);
            end
            audit = mergeRollingAudit(audit, preinitialAudit);
            if preinitialShieldApplied
                capacityState = trialCapacity;
            end
        end
        allActiveMask = true(nodeCount, 1);
        triggerLoad = step21_cascade_utils('state_load', adjacency, ...
            triggerDemand, allActiveMask);
        preinitialThreshold = capacityState + ...
            tolerance .* max(capacityState, 1);
        effectiveInitialFailureMask = triggerLoad > preinitialThreshold;
    end
    activeMask = ~effectiveInitialFailureMask;
    finalFailureMask = effectiveInitialFailureMask;
    currentDemand = double(baseDemandMatrices(:, :, forcingIndex));
    originalDemand = currentDemand;
    capacityThreshold = capacityState + tolerance .* max(capacityState, 1);
    learnedHorizonRounds = horizonRounds;
    serviceGuarded = policyType == 15 || policyType == 16 || ...
        policyType == 17 || policyType == 18;
    if policyType == 15
        learnedHorizonRounds = adaptiveState.WarningHorizonRounds;
    end
    effectiveDecisionSlots = maximumDecisionSlots;
    if policyType == 11
        effectiveDecisionSlots = 6;
    elseif policyType == 16
        effectiveDecisionSlots = 4;
    elseif policyType == 17 || policyType == 18
        effectiveDecisionSlots = 3;
    end
    roundBudget = totalBudget ./ effectiveDecisionSlots;
    firstFailureMask = false(nodeCount, 1);
    postTriggerRoundCount = 0;
    decisionSlotCount = double(preinitialShieldApplied);
    actionCount = double(preinitialShieldApplied);
    usedBudget = preinitialShieldBudget;
    abstentionCount = double(policyType == 18 && ~preinitialShieldApplied);
    operatorReduction = 0;
    selectedCandidateID = preinitialShieldCandidateID;
    selectedActionFraction = preinitialShieldBudget ./ max(totalBudget, eps);
    feedbackChosenObjectiveSum = 0.0;
    feedbackTeacherObjectiveSum = 0.0;
    feedbackDecisionCount = 0;
    feedbackRegretSum = 0.0;
    feedbackChosenFeatureSum = zeros(1, 3);
    feedbackTeacherFeatureSum = zeros(1, 3);
    feedbackChosenActionID = 0;
    feedbackTeacherActionID = 0;
    certifiedFailureFraction = preinitialCertifiedFailure;
    certifiedServiceLoss = preinitialCertifiedService;
    serviceGuardRejectedCount = 0;
    preTriggerUsed = false;

    while true
        [currentLoad, ~, largestComponentSize, servedDemand] = ...
            step21_cascade_utils('state_load', adjacency, ...
            currentDemand, activeMask);
        newlyFailedMask = activeMask & currentLoad > capacityThreshold;
        referenceLoad = intactRoutingMatrix * ...
            currentDemand(forwardLinearIndex);
        clock = step21_cascade_utils('clock_state', referenceLoad, ...
            currentLoad, capacityState, activeMask, riskFloor, learnedHorizonRounds, ...
            windowRounds, tolerance);
        preTriggerEligible = (policyType == 13 || policyType == 14 || ...
            policyType == 15 || policyType == 17) && ...
            ~preTriggerUsed && ...
            postTriggerRoundCount == 0 && decisionSlotCount == 0 && ...
            ~any(newlyFailedMask) && any(clock.AtRiskMask & ...
            isfinite(clock.TimeToThreshold) & ...
            clock.TimeToThreshold <= learnedHorizonRounds);
        if ~any(newlyFailedMask) && ~preTriggerEligible, break; end
        isPreTriggerRound = preTriggerEligible;
        if isPreTriggerRound
            preTriggerUsed = true;
        else
            postTriggerRoundCount = postTriggerRoundCount + 1;
        end
        if ~isPreTriggerRound && ~any(firstFailureMask)
            firstFailureMask = newlyFailedMask;
        end
        finalFailureMask(newlyFailedMask) = true;
        activeMask(newlyFailedMask) = false;
        assert(postTriggerRoundCount <= nodeCount + ...
            double(policyType == 13 || policyType == 14 || ...
            policyType == 15 || policyType == 17), ...
            'A Step24B rolling cascade exceeded the node count.');

        if isPreTriggerRound && (policyType == 13 || policyType == 14 || ...
                policyType == 15 || policyType == 17)
            remainingBudget = max(0, totalBudget - usedBudget);
            reserveBudget = min(roundBudget, remainingBudget);
            if policyType == 17
                reserveBudget = remainingBudget;
            elseif policyType == 15
                reserveBudget = reserveBudget .* adaptiveState.ActionFraction;
            end
            if reserveBudget <= tolerance
                abstentionCount = abstentionCount + 1;
                continue;
            end
            if policyType == 17
                [trialCapacityState, preTriggerCandidateID, ...
                    trialCertifiedFailure, trialCertifiedService, ...
                    preTriggerFeasible, preTriggerAudit] = ...
                    selectAttackImpactPretriggerCapacity(adjacency, ...
                    physicalDistances, baseDemandMatrices, forcingIndex, ...
                    intactRoutingMatrix, forwardLinearIndex, currentDemand, ...
                    capacityState, activeMask, originalTotalDemand, ...
                    referenceLoad, currentLoad, clock, reserveBudget, ...
                    capacityGroupNodeCount, targetGroupID, bundleLookup, ...
                    bundleCount, riskFloor, horizonRounds, windowRounds, ...
                    tolerance, strictRiskTolerance, psdTolerance);
                audit = mergeRollingAudit(audit, preTriggerAudit);
                if ~preTriggerFeasible
                    serviceGuardRejectedCount = serviceGuardRejectedCount + 1;
                    abstentionCount = abstentionCount + 1;
                    continue;
                end
                selectedCandidateID = -100 - preTriggerCandidateID;
                selectedActionFraction = max(selectedActionFraction, ...
                    min(1.0, reserveBudget ./ max(totalBudget, eps)));
                certifiedFailureFraction = trialCertifiedFailure;
                certifiedServiceLoss = trialCertifiedService;
            else
                urgentIDs = find(clock.AtRiskMask & ...
                    isfinite(clock.TimeToThreshold) & ...
                    clock.TimeToThreshold <= learnedHorizonRounds);
                [~, urgencyOrder] = sort(clock.TimeToThreshold(urgentIDs), ...
                    'ascend');
                reserveCount = min(3, numel(urgentIDs));
                reserveIDs = urgentIDs(urgencyOrder(1:reserveCount));
                reserveTimes = clock.TimeToThreshold(reserveIDs);
                reserveWeights = 1 ./ max(reserveTimes, tolerance);
                reserveWeights = reserveWeights ./ sum(reserveWeights);
                trialCapacityState = capacityState;
                trialCapacityState(reserveIDs) = ...
                    trialCapacityState(reserveIDs) + ...
                    reserveBudget .* reserveWeights;
            end
            if policyType == 15
                [baseCertifiedFailure, baseCertifiedService] = ...
                    deterministicCascadeCertificate(adjacency, currentDemand, ...
                    capacityState, activeMask, originalTotalDemand, tolerance);
                [trialCertifiedFailure, trialCertifiedService] = ...
                    deterministicCascadeCertificate(adjacency, currentDemand, ...
                    trialCapacityState, activeMask, originalTotalDemand, tolerance);
                audit.ServiceCertificateEvaluationCount = ...
                    audit.ServiceCertificateEvaluationCount + 2;
                audit.MaximumServiceCertificateExcess = max( ...
                    audit.MaximumServiceCertificateExcess, ...
                    trialCertifiedService - baseCertifiedService);
                if trialCertifiedService > baseCertifiedService + tolerance
                    audit.PreTriggerServiceCertificateViolationCount = ...
                        audit.PreTriggerServiceCertificateViolationCount + 1;
                    serviceGuardRejectedCount = serviceGuardRejectedCount + 1;
                    abstentionCount = abstentionCount + 1;
                    continue;
                end
                certifiedFailureFraction = trialCertifiedFailure;
                certifiedServiceLoss = trialCertifiedService;
            end
            capacityState = trialCapacityState;
            capacityThreshold = capacityState + ...
                tolerance .* max(capacityState, 1);
            decisionSlotCount = decisionSlotCount + 1;
            actionCount = actionCount + 1;
            usedBudget = usedBudget + reserveBudget;
            if policyType == 15
                selectedCandidateID = -1;
                selectedActionFraction = max(selectedActionFraction, ...
                    reserveBudget ./ max(roundBudget, eps));
            end
            continue;
        end

        % Policies 0 and 1 are the no-action references. All actions occur
        % only after the current failure wave has been committed.
        if policyType <= 1 || decisionSlotCount >= effectiveDecisionSlots
            continue;
        end
        decisionSlotCount = decisionSlotCount + 1;
        if policyType == 13 || policyType == 14 || policyType == 15 || ...
                policyType == 16 || policyType == 17 || policyType == 18
            remainingBudget = max(0, totalBudget - usedBudget);
            actionRoundBudget = min(roundBudget, remainingBudget);
            if policyType == 15
                actionRoundBudget = actionRoundBudget .* ...
                    adaptiveState.ActionFraction;
            elseif policyType == 17 || (policyType == 18 && all(viewMask))
                % Pre-registered synchrony-adaptive pulse budget. The total
                % budget remains locked; only its timing across slots moves.
                synchrony = min(max(clock.Q, 0), 1);
                actionRoundBudget = min(remainingBudget, ...
                    roundBudget .* (1 + 1.5 .* synchrony));
            elseif policyType == 18 && viewMask(1)
                synchrony = min(max(clock.Q, 0), 1);
                actionRoundBudget = min(remainingBudget, ...
                    roundBudget .* (1 + 1.5 .* synchrony));
                projectionAudit.KFeatureReadCount = ...
                    projectionAudit.KFeatureReadCount + 1;
            end
            if actionRoundBudget <= tolerance
                abstentionCount = abstentionCount + 1;
                continue;
            end
        else
            actionRoundBudget = roundBudget;
        end

        postWaveLoad = step21_cascade_utils('state_load', ...
            adjacency, currentDemand, activeMask);
        referenceLoad = intactRoutingMatrix * ...
            currentDemand(forwardLinearIndex);
        if all(viewMask)
            serviceLoads = currentServiceLoads(adjacency, ...
                baseDemandMatrices, forcingIndex, currentDemand, activeMask, ...
                candidateCurrentOnly);
            [baseOmega, damageModes, explicitMismatch, rangeViolation] = ...
                operatorForDemand(adjacency, currentDemand, referenceLoad, ...
                postWaveLoad, serviceLoads, capacityState, activeMask, ...
                riskFloor, horizonRounds, windowRounds, tolerance, true);
            audit.MaximumExplicitOperatorMismatch = max( ...
                audit.MaximumExplicitOperatorMismatch, explicitMismatch);
            audit.OperatorRangeViolationCount = ...
                audit.OperatorRangeViolationCount + rangeViolation;
        else
            if viewMask(3)
                serviceLoads = currentServiceLoads(adjacency, ...
                    baseDemandMatrices, forcingIndex, currentDemand, ...
                    activeMask, candidateCurrentOnly);
                projectionAudit.FFeatureReadCount = ...
                    projectionAudit.FFeatureReadCount + 1;
            else
                serviceLoads = zeros(nodeCount, 1);
            end
            baseOmega = 1.0;
            explicitMismatch = 0;
            rangeViolation = 0;
            if viewMask(1) && viewMask(2)
                [~, damageModes, ~, ~] = operatorForDemand(adjacency, ...
                    currentDemand, referenceLoad, postWaveLoad, ...
                    zeros(nodeCount, 1), capacityState, activeMask, ...
                    riskFloor, horizonRounds, windowRounds, tolerance, false);
                projectionAudit.KFeatureReadCount = ...
                    projectionAudit.KFeatureReadCount + 1;
                projectionAudit.PFeatureReadCount = ...
                    projectionAudit.PFeatureReadCount + 1;
            else
                damageModes = zeros(nodeCount, 0);
            end
        end

        [routeCatalog, pairSource, pairTarget, pairComponent, ...
            componentLabels] = activeRoutingCatalog(adjacency, activeMask);
        if all(viewMask)
            eligible = numel(pairSource) >= 2 && ~isempty(damageModes) && ...
                baseOmega > tolerance;
        else
            eligible = numel(pairSource) >= 2;
        end
        if ~eligible
            abstentionCount = abstentionCount + 1;
            continue;
        end

        normalizedRoutes = routeCatalog ./ max(capacityState, eps);
        if all(viewMask)
            operatorExposure = sum( ...
                (damageModes.' * normalizedRoutes) .^ 2, 1).';
            currentStress = max(postWaveLoad ./ max(capacityState, eps), 0);
            pairDemand = max(currentDemand(sub2ind(size(adjacency), ...
                pairSource, pairTarget)), 0);
            routeStress = sum(normalizedRoutes .* currentStress, 1).';
            routeCentrality = sum(normalizedRoutes, 1).';
            exposureScale = max(max(operatorExposure), tolerance);
            stressScale = max(max(routeStress), tolerance);
            demandScale = max(max(pairDemand), tolerance);
            centralityScale = max(max(routeCentrality), tolerance);
            robustPairExposure = operatorExposure ./ exposureScale + ...
                2.0 .* routeStress ./ stressScale + ...
                0.5 .* pairDemand ./ demandScale + ...
                0.5 .* routeCentrality ./ centralityScale;
            serviceNodePressure = max(double(serviceLoads), [], 2);
            serviceRouteExposure = sum(normalizedRoutes .* ...
                serviceNodePressure, 1).';
            serviceRouteScale = max(max(serviceRouteExposure), tolerance);
        else
            pairCountActive = numel(pairSource);
            robustPairExposure = zeros(pairCountActive, 1);
            operatorExposure = zeros(pairCountActive, 1);
            serviceRouteExposure = zeros(pairCountActive, 1);
            if viewMask(1) && viewMask(2) && ~isempty(damageModes)
                operatorExposure = sum( ...
                    (damageModes.' * normalizedRoutes) .^ 2, 1).';
                robustPairExposure = robustPairExposure + ...
                    operatorExposure ./ max(max(operatorExposure), tolerance);
            end
            if viewMask(2)
                currentStress = max(postWaveLoad ./ ...
                    max(capacityState, eps), 0);
                routeStress = sum(normalizedRoutes .* currentStress, 1).';
                routeCentrality = sum(normalizedRoutes, 1).';
                robustPairExposure = robustPairExposure + ...
                    2.0 .* routeStress ./ max(max(routeStress), tolerance) + ...
                    0.5 .* routeCentrality ./ ...
                    max(max(routeCentrality), tolerance);
                projectionAudit.PFeatureReadCount = ...
                    projectionAudit.PFeatureReadCount + 1;
            end
            if viewMask(3)
                pairDemand = max(currentDemand(sub2ind(size(adjacency), ...
                    pairSource, pairTarget)), 0);
                serviceNodePressure = max(double(serviceLoads), [], 2);
                serviceRouteExposure = sum(normalizedRoutes .* ...
                    serviceNodePressure, 1).';
                robustPairExposure = robustPairExposure + ...
                    0.5 .* pairDemand ./ max(max(pairDemand), tolerance);
                projectionAudit.FFeatureReadCount = ...
                    projectionAudit.FFeatureReadCount + 1;
            end
            if ~any(viewMask)
                robustPairExposure = ones(pairCountActive, 1);
            end
            serviceRouteScale = max(max(serviceRouteExposure), tolerance);
        end
        servicePairExposure = robustPairExposure + ...
            4.0 .* serviceRouteExposure ./ serviceRouteScale;
        servicePairExposureStrong = robustPairExposure + ...
            8.0 .* serviceRouteExposure ./ serviceRouteScale;
        servicePairExposureUltra = robustPairExposure + ...
            16.0 .* serviceRouteExposure ./ serviceRouteScale;
        performEigenAudit = policyType == 2 && decisionSlotCount == 1;
        [baseRisk, graphAudit] = threeGraphRisk( ...
            adjacency, physicalDistances, activeMask, currentDemand, ...
            baseDemandMatrices, forcingIndex, intactRoutingMatrix, ...
            forwardLinearIndex, capacityState, targetGroupID, bundleLookup, ...
            bundleCount, riskFloor, horizonRounds, windowRounds, ...
            tolerance, psdTolerance, performEigenAudit, viewMask, ...
            functionalCurrentOnly);
        audit = mergeGraphAudit(audit, graphAudit);

        if policyType == 17 || policyType == 18
            % Existing reference candidates, followed by three concentrated
            % single-node families: 100% capacity (23--42), 80% capacity /
            % 20% demand (43--62), 50% capacity / 50% demand (63--82), and
            % service-path weighted 50% capacity / 50% demand (83--102),
            % plus 20% capacity / 80% demand (103--122), 10% capacity /
            % 90% demand (123--142), and 5% capacity / 95% demand
            % (143--162), followed by one-node and two-node 1% capacity /
            % 99% demand service-path families (163--182 and 183--202), and
            % one-node and two-node 0.1% capacity / 99.9% demand families
            % (203--222 and 223--242) using an ultra service-path score,
            % plus two-node service-dominant capacity-only pulses (243--262).
            % Every candidate uses the same locked total action-round budget.
            [baseCertifiedFailure, baseCertifiedService] = ...
                deterministicCascadeCertificate(adjacency, currentDemand, ...
                capacityState, activeMask, originalTotalDemand, tolerance);
            audit.ServiceCertificateEvaluationCount = ...
                audit.ServiceCertificateEvaluationCount + 1;
            pulseCandidateCount = 262;
            pulseCapacity = cell(pulseCandidateCount, 1);
            pulseDemand = cell(pulseCandidateCount, 1);
            pulseRisk = cell(pulseCandidateCount, 1);
            pulseBudget = zeros(pulseCandidateCount, 1);
            pulseFailure = inf(pulseCandidateCount, 1);
            pulseService = inf(pulseCandidateCount, 1);
            pulseFeasible = false(pulseCandidateCount, 1);
            pulseSafe = false(pulseCandidateCount, 1);
            for pulseCandidateIndex = 1:pulseCandidateCount
                isHybridCandidate = pulseCandidateIndex == 9 || ...
                    pulseCandidateIndex == 10 || ...
                    (pulseCandidateIndex >= 15 && ...
                    pulseCandidateIndex <= 22) || ...
                    (pulseCandidateIndex >= 43 && ...
                    pulseCandidateIndex <= 242);
                if pulseCandidateIndex <= 8
                    pulseMode = ceil(pulseCandidateIndex ./ 2);
                elseif pulseCandidateIndex <= 10
                    pulseMode = 4;
                elseif pulseCandidateIndex <= 12
                    pulseMode = 5;
                elseif pulseCandidateIndex <= 14
                    pulseMode = 6;
                else
                    pulseMode = 7;
                end
                if pulseCandidateIndex >= 243
                    pulseMode = 6;
                end
                pulseNodeCount = capacityGroupNodeCount;
                if pulseCandidateIndex >= 23
                    pulseNodeCount = 1;
                end
                if pulseCandidateIndex >= 223
                    pulseNodeCount = 2;
                elseif pulseCandidateIndex >= 183
                    pulseNodeCount = 2;
                end
                if pulseMode == 4
                    pulseNodeCount = capacityGroupNodeCount + 2;
                end
                if pulseCandidateIndex >= 243
                    phaseOffset = pulseCandidateIndex - 243;
                elseif pulseCandidateIndex >= 223
                    phaseOffset = pulseCandidateIndex - 223;
                elseif pulseCandidateIndex >= 203
                    phaseOffset = pulseCandidateIndex - 203;
                elseif pulseCandidateIndex >= 183
                    phaseOffset = pulseCandidateIndex - 183;
                elseif pulseCandidateIndex >= 163
                    phaseOffset = pulseCandidateIndex - 163;
                elseif pulseCandidateIndex >= 143
                    phaseOffset = pulseCandidateIndex - 143;
                elseif pulseCandidateIndex >= 123
                    phaseOffset = pulseCandidateIndex - 123;
                elseif pulseCandidateIndex >= 103
                    phaseOffset = pulseCandidateIndex - 103;
                elseif pulseCandidateIndex >= 83
                    phaseOffset = pulseCandidateIndex - 83;
                elseif pulseCandidateIndex >= 63
                    phaseOffset = pulseCandidateIndex - 63;
                elseif pulseCandidateIndex >= 43
                    phaseOffset = pulseCandidateIndex - 43;
                elseif pulseCandidateIndex >= 23
                    phaseOffset = pulseCandidateIndex - 23;
                else
                    phaseOffset = mod(pulseCandidateIndex - 1, 2);
                end
                pulsePhase = capacityGroupPhaseStride .* ...
                    (decisionSlotCount - 1) + phaseOffset;
                capacityCandidateBudget = actionRoundBudget;
                demandCandidateBudget = 0.0;
                candidateDemand = currentDemand;
                repeatedCandidateDemand = currentDemand;
                demandActualBudget = 0.0;
                repeatedDemandActualBudget = 0.0;
                candidatePairExposure = robustPairExposure;
                if pulseCandidateIndex >= 83
                    candidatePairExposure = servicePairExposure;
                end
                if pulseCandidateIndex >= 143
                    candidatePairExposure = servicePairExposureStrong;
                end
                if pulseCandidateIndex >= 203
                    candidatePairExposure = servicePairExposureUltra;
                end
                if isHybridCandidate
                    demandFraction = 0.50;
                    if pulseCandidateIndex >= 203
                        demandFraction = 0.999;
                    elseif pulseCandidateIndex >= 163
                        demandFraction = 0.99;
                    elseif pulseCandidateIndex >= 143
                        demandFraction = 0.95;
                    elseif pulseCandidateIndex >= 123
                        demandFraction = 0.90;
                    elseif pulseCandidateIndex >= 103
                        demandFraction = 0.80;
                    elseif pulseCandidateIndex >= 43 && ...
                            pulseCandidateIndex <= 62
                        demandFraction = 0.20;
                    elseif pulseCandidateIndex >= 63
                        demandFraction = 0.50;
                    end
                    if pulseCandidateIndex >= 17 && ...
                            pulseCandidateIndex <= 18
                        demandFraction = 0.80;
                    elseif pulseCandidateIndex >= 19 && ...
                            pulseCandidateIndex <= 20
                        demandFraction = 0.20;
                    elseif pulseCandidateIndex >= 21 && ...
                            pulseCandidateIndex <= 22
                        demandFraction = 0.90;
                    end
                    demandCandidateBudget = demandFraction .* ...
                        actionRoundBudget;
                    capacityCandidateBudget = (1 - demandFraction) .* ...
                        actionRoundBudget;
                    [candidateDemand, demandFeasible] = ...
                        buildStrongProtonGroupBundle(currentDemand, ...
                        pairSource, pairTarget, pairComponent, ...
                        candidatePairExposure, demandCandidateBudget, ...
                        maximumDonorFraction, phaseOffset, tolerance);
                    [repeatedCandidateDemand, repeatedDemandFeasible] = ...
                        buildStrongProtonGroupBundle(currentDemand, ...
                        pairSource, pairTarget, pairComponent, ...
                        candidatePairExposure, demandCandidateBudget, ...
                        maximumDonorFraction, phaseOffset, tolerance);
                    if demandFeasible
                        [~, demandActualBudget] = auditMirrorDemand( ...
                            currentDemand, candidateDemand, componentLabels, ...
                            tolerance);
                    end
                    if repeatedDemandFeasible
                        [~, repeatedDemandActualBudget] = auditMirrorDemand( ...
                            currentDemand, repeatedCandidateDemand, ...
                            componentLabels, tolerance);
                    end
                else
                    demandFeasible = true;
                    repeatedDemandFeasible = true;
                end
                [currentCapacityCandidate, currentFeasible, currentBudget, ...
                    pulseProjectionAudit] = buildCapacityPulseByMask(clock, ...
                    capacityState, activeMask, capacityCandidateBudget, ...
                    pulseNodeCount, pulsePhase, tolerance, serviceLoads, ...
                    pulseMode, damageModes, postWaveLoad, riskFloor, viewMask, ...
                    diagnosticFeaturePermutation);
                projectionAudit = mergeProjectionAudit( ...
                    projectionAudit, pulseProjectionAudit);
                [repeatedCapacityCandidate, repeatedFeasible, ...
                    repeatedBudget] = buildCapacityPulseByMask(clock, ...
                    capacityState, activeMask, capacityCandidateBudget, ...
                    pulseNodeCount, pulsePhase, tolerance, ...
                    serviceLoads, pulseMode, damageModes, postWaveLoad, ...
                    riskFloor, viewMask, diagnosticFeaturePermutation);
                audit.CandidateReproducibilityMismatchCount = ...
                    audit.CandidateReproducibilityMismatchCount + double( ...
                    demandFeasible ~= repeatedDemandFeasible || ...
                    (demandFeasible && maximumAbsolute(candidateDemand - ...
                    repeatedCandidateDemand) > tolerance) || ...
                    abs(demandActualBudget - repeatedDemandActualBudget) > ...
                    tolerance || currentFeasible ~= repeatedFeasible || ...
                    abs(currentBudget - repeatedBudget) > tolerance || ...
                    (currentFeasible && maximumAbsolute( ...
                    currentCapacityCandidate - repeatedCapacityCandidate) > ...
                    tolerance));
                if ~demandFeasible || ~currentFeasible || ...
                        currentBudget <= tolerance
                    continue;
                end
                pulseFeasible(pulseCandidateIndex) = true;
                pulseCapacity{pulseCandidateIndex} = ...
                    currentCapacityCandidate;
                pulseDemand{pulseCandidateIndex} = candidateDemand;
                pulseBudget(pulseCandidateIndex) = ...
                    currentBudget + demandActualBudget;
                [pulseRisk{pulseCandidateIndex}, pulseGraphAudit] = ...
                    threeGraphRisk(adjacency, physicalDistances, ...
                    activeMask, candidateDemand, baseDemandMatrices, ...
                    forcingIndex, intactRoutingMatrix, forwardLinearIndex, ...
                    currentCapacityCandidate, targetGroupID, bundleLookup, ...
                    bundleCount, riskFloor, horizonRounds, windowRounds, ...
                    tolerance, psdTolerance, false, viewMask, ...
                    functionalCurrentOnly);
                audit = mergeGraphAudit(audit, pulseGraphAudit);
                [pulseFailure(pulseCandidateIndex), ...
                    pulseService(pulseCandidateIndex)] = ...
                    deterministicCascadeCertificate(adjacency, ...
                    candidateDemand, currentCapacityCandidate, activeMask, ...
                    originalTotalDemand, tolerance);
                audit.ServiceCertificateEvaluationCount = ...
                    audit.ServiceCertificateEvaluationCount + 1;
                audit.MaximumServiceCertificateExcess = max( ...
                    audit.MaximumServiceCertificateExcess, ...
                    pulseService(pulseCandidateIndex) - ...
                    baseCertifiedService);
                currentRisk = pulseRisk{pulseCandidateIndex};
                pulseSafe(pulseCandidateIndex) = ...
                    viewRiskGatePass(currentRisk, baseRisk, viewMask, ...
                    tolerance, strictRiskTolerance) && ...
                    pulseFailure(pulseCandidateIndex) <= ...
                    baseCertifiedFailure + tolerance && ...
                    pulseService(pulseCandidateIndex) <= ...
                    baseCertifiedService + tolerance;
                audit.RejectedUnsafeThreeGraphTrialCount = ...
                    audit.RejectedUnsafeThreeGraphTrialCount + ...
                    double(~pulseSafe(pulseCandidateIndex));
            end
            safePulseIDs = find(pulseFeasible & pulseSafe);
            if isempty(safePulseIDs)
                serviceGuardRejectedCount = serviceGuardRejectedCount + ...
                    double(any(pulseFeasible));
                abstentionCount = abstentionCount + 1;
                continue;
            end
            failureDenominator = max(baseCertifiedFailure, 1 ./ nodeCount);
            serviceDenominator = max(baseCertifiedService, 1 ./ nodeCount);
            normalizedFailure = pulseFailure ./ failureDenominator;
            normalizedService = pulseService ./ serviceDenominator;
            balancedWorst = max(normalizedFailure, normalizedService);
            balancedSum = normalizedFailure + normalizedService;
            pulseJ = inf(pulseCandidateCount, 1);
            % Geometry-conditioned blind selector.  The frozen calibration
            % state is read here by policy 17; candidates within a small
            % certificate margin are ranked by the learned K/P/F view mix.
            stateWeights = max(double(adaptiveState.ViewWeights(:)), 0);
            stateWeights = stateWeights ./ max(sum(stateWeights), eps);
            baseLayerRisk = max([baseRisk.K, baseRisk.P, baseRisk.F], tolerance);
            pulseGeometryScore = inf(pulseCandidateCount, 1);
            for pulseCandidateIndex = safePulseIDs(:).'
                pulseJ(pulseCandidateIndex) = ...
                    pulseRisk{pulseCandidateIndex}.J;
                pulseLayerRatio = [pulseRisk{pulseCandidateIndex}.K, ...
                    pulseRisk{pulseCandidateIndex}.P, ...
                    pulseRisk{pulseCandidateIndex}.F] ./ baseLayerRisk;
                pulseGeometryScore(pulseCandidateIndex) = ...
                    stateWeights.' * pulseLayerRatio(:);
            end
            % Fixed service-first calibration rule (pre-registered before this
            % run): terminal service loss is the primary local objective,
            % failure is the tie-breaker, and graph certificate J is the final
            % tie-breaker.  pulseSafeIDs already enforce non-worse failure,
            % service, P/F, and strict J relative to the current state, so this
            % ordering can improve service without accepting a locally harmful
            % action.  The old balanced selector is retained only as a
            % diagnostic quantity and is deliberately not used for selection.
            serviceFirstPrimary = normalizedService;
            serviceFirstSecondary = normalizedFailure;
            selectedPulseID = lockedLexicographicCandidate(safePulseIDs, ...
                serviceFirstPrimary, serviceFirstSecondary, pulseJ, tolerance);
            selectedCandidateID = selectedPulseID;
            trialCapacityState = pulseCapacity{selectedPulseID};
            trialCertifiedFailure = pulseFailure(selectedPulseID);
            trialCertifiedService = pulseService(selectedPulseID);
            selectedPulseBudget = pulseBudget(selectedPulseID);
            trialDemand = pulseDemand{selectedPulseID};
            [hybridMoveAudit, ~] = auditMirrorDemand(currentDemand, ...
                trialDemand, componentLabels, tolerance);
            audit = mergeMoveAudit(audit, hybridMoveAudit);
            currentDemand = trialDemand;
            capacityState = trialCapacityState;
            capacityThreshold = capacityState + ...
                tolerance .* max(capacityState, 1);
            actionCount = actionCount + 1;
            usedBudget = usedBudget + selectedPulseBudget;
            audit.MaximumRoundBudgetMismatch = max( ...
                audit.MaximumRoundBudgetMismatch, ...
                max(0, selectedPulseBudget - actionRoundBudget));
            certifiedFailureFraction = trialCertifiedFailure;
            certifiedServiceLoss = trialCertifiedService;
            continue;
        end

        candidateDemand = cell(candidateCount, 1);
        candidateRisk = cell(candidateCount, 1);
        candidateOmega = inf(candidateCount, 1);
        candidateK = inf(candidateCount, 1);
        candidateP = inf(candidateCount, 1);
        candidateF = inf(candidateCount, 1);
        candidateJ = inf(candidateCount, 1);
        candidateCertifiedFailure = inf(candidateCount, 1);
        candidateCertifiedServiceLoss = inf(candidateCount, 1);
        candidateServiceSafe = false(candidateCount, 1);
        feasibleCandidate = false(candidateCount, 1);
        if serviceGuarded
            [baseCertifiedFailure, baseCertifiedService] = ...
                deterministicCascadeCertificate(adjacency, currentDemand, ...
                capacityState, activeMask, originalTotalDemand, tolerance);
            audit.ServiceCertificateEvaluationCount = ...
                audit.ServiceCertificateEvaluationCount + 1;
        else
            baseCertifiedFailure = NaN;
            baseCertifiedService = NaN;
        end
        for candidateIndex = 1:candidateCount
            candidatePhase = candidateIndex - 1;
            if policyType == 16
                candidatePhase = 2 .* (decisionSlotCount - 1) + ...
                    candidatePhase;
                [currentCandidate, feasible] = ...
                    buildStrongProtonGroupBundle(currentDemand, ...
                    pairSource, pairTarget, pairComponent, ...
                    operatorExposure, actionRoundBudget, ...
                    maximumDonorFraction, candidatePhase, tolerance);
                [repeatedCandidate, repeatedFeasible] = ...
                    buildStrongProtonGroupBundle(currentDemand, ...
                    pairSource, pairTarget, pairComponent, ...
                    operatorExposure, actionRoundBudget, ...
                    maximumDonorFraction, candidatePhase, tolerance);
            else
                [currentCandidate, feasible] = buildMirrorBundle( ...
                    currentDemand, pairSource, pairTarget, pairComponent, ...
                    operatorExposure, actionRoundBudget, maximumDonorFraction, ...
                    candidatePhase, tolerance);
                [repeatedCandidate, repeatedFeasible] = buildMirrorBundle( ...
                    currentDemand, pairSource, pairTarget, pairComponent, ...
                    operatorExposure, actionRoundBudget, maximumDonorFraction, ...
                    candidatePhase, tolerance);
            end
            audit.CandidateReproducibilityMismatchCount = ...
                audit.CandidateReproducibilityMismatchCount + double( ...
                feasible ~= repeatedFeasible || (feasible && ...
                maximumAbsolute(currentCandidate - repeatedCandidate) > ...
                tolerance));
            if ~feasible, continue; end

            feasibleCandidate(candidateIndex) = true;
            candidateDemand{candidateIndex} = currentCandidate;
            [candidateOmega(candidateIndex), currentMismatch, ...
                currentRangeViolation] = scoreCurrentDemand( ...
                adjacency, currentCandidate, baseDemandMatrices, ...
                forcingIndex, intactRoutingMatrix, forwardLinearIndex, ...
                capacityState, activeMask, riskFloor, horizonRounds, ...
                windowRounds, tolerance, candidateIndex == 1);
            audit.MaximumExplicitOperatorMismatch = max( ...
                audit.MaximumExplicitOperatorMismatch, currentMismatch);
            audit.OperatorRangeViolationCount = ...
                audit.OperatorRangeViolationCount + currentRangeViolation;

            [candidateRisk{candidateIndex}, currentGraphAudit] = ...
                threeGraphRisk(adjacency, physicalDistances, activeMask, ...
                currentCandidate, baseDemandMatrices, forcingIndex, ...
                intactRoutingMatrix, forwardLinearIndex, capacityState, ...
                targetGroupID, bundleLookup, bundleCount, riskFloor, ...
                horizonRounds, windowRounds, tolerance, psdTolerance, false);
            audit = mergeGraphAudit(audit, currentGraphAudit);
            candidateK(candidateIndex) = ...
                candidateRisk{candidateIndex}.K;
            candidateP(candidateIndex) = ...
                candidateRisk{candidateIndex}.P;
            candidateF(candidateIndex) = ...
                candidateRisk{candidateIndex}.F;
            candidateJ(candidateIndex) = ...
                candidateRisk{candidateIndex}.J;
            if serviceGuarded
                [candidateCertifiedFailure(candidateIndex), ...
                    candidateCertifiedServiceLoss(candidateIndex)] = ...
                    deterministicCascadeCertificate(adjacency, currentCandidate, ...
                    capacityState, activeMask, originalTotalDemand, tolerance);
                candidateServiceSafe(candidateIndex) = ...
                    candidateCertifiedServiceLoss(candidateIndex) <= ...
                    baseCertifiedService + tolerance;
                audit.ServiceCertificateEvaluationCount = ...
                    audit.ServiceCertificateEvaluationCount + 1;
                audit.MaximumServiceCertificateExcess = max( ...
                    audit.MaximumServiceCertificateExcess, ...
                    candidateCertifiedServiceLoss(candidateIndex) - ...
                    baseCertifiedService);
                if candidateIndex == 1
                    [repeatedCertifiedFailure, repeatedCertifiedService] = ...
                        deterministicCascadeCertificate(adjacency, repeatedCandidate, ...
                        capacityState, activeMask, originalTotalDemand, tolerance);
                    audit.ServiceCertificateEvaluationCount = ...
                        audit.ServiceCertificateEvaluationCount + 1;
                    audit.ServiceCertificateReproducibilityMismatchCount = ...
                        audit.ServiceCertificateReproducibilityMismatchCount + ...
                        double(maximumAbsolute([ ...
                        candidateCertifiedFailure(candidateIndex) - ...
                        repeatedCertifiedFailure; ...
                        candidateCertifiedServiceLoss(candidateIndex) - ...
                        repeatedCertifiedService]) > tolerance);
                end
            end

            if candidateIndex == 1
                [repeatedRisk, ~] = threeGraphRisk(adjacency, ...
                    physicalDistances, activeMask, repeatedCandidate, ...
                    baseDemandMatrices, forcingIndex, intactRoutingMatrix, ...
                    forwardLinearIndex, capacityState, targetGroupID, ...
                    bundleLookup, bundleCount, riskFloor, horizonRounds, ...
                    windowRounds, tolerance, psdTolerance, false);
                riskMismatch = maximumAbsolute([ ...
                    candidateRisk{candidateIndex}.K - repeatedRisk.K; ...
                    candidateRisk{candidateIndex}.P - repeatedRisk.P; ...
                    candidateRisk{candidateIndex}.F - repeatedRisk.F; ...
                    candidateRisk{candidateIndex}.J - repeatedRisk.J]);
                audit.GraphRiskReproducibilityMismatchCount = ...
                    audit.GraphRiskReproducibilityMismatchCount + ...
                    double(riskMismatch > tolerance);
            end
        end

        feasibleIDs = find(feasibleCandidate);
        selectedID = NaN;
        if ~isempty(feasibleIDs)
            switch policyType
                case 2 % Matched deterministic pseudo-random baseline
                    proposedID = matchedRandomCandidateSequence( ...
                        min(decisionSlotCount, ...
                        numel(matchedRandomCandidateSequence)));
                    if feasibleCandidate(proposedID)
                        selectedID = proposedID;
                    end
                case 3 % Omega-only
                    reducingIDs = find(feasibleCandidate & ...
                        candidateOmega < ...
                        baseOmega - strictRiskTolerance);
                    selectedID = lockedLexicographicCandidate( ...
                        reducingIDs, candidateOmega, candidateJ, ...
                        candidateP, tolerance);
                case 4 % K-only
                    selectedID = lockedLexicographicCandidate( ...
                        feasibleIDs, candidateK, candidateJ, ...
                        candidateOmega, tolerance);
                case 5 % P-only
                    selectedID = lockedLexicographicCandidate( ...
                        feasibleIDs, candidateP, candidateJ, ...
                        candidateOmega, tolerance);
                case 6 % F-only
                    selectedID = lockedLexicographicCandidate( ...
                        feasibleIDs, candidateF, candidateJ, ...
                        candidateOmega, tolerance);
                case 7 % Full three-graph roaming with active abstention
                    safeIDs = find(feasibleCandidate & ...
                        candidateP <= baseRisk.P + tolerance & ...
                        candidateF <= baseRisk.F + tolerance & ...
                        candidateJ < baseRisk.J - strictRiskTolerance);
                    selectedID = lockedLexicographicCandidate( ...
                        safeIDs, candidateJ, candidateP, ...
                        candidateF, tolerance);
                case 9 % Dominance-gated K/P/F role selection
                    layerRisk = [baseRisk.K, baseRisk.P, baseRisk.F];
                    maximumLayerRisk = max(layerRisk);
                    dominantRole = find(layerRisk >= ...
                        maximumLayerRisk - tolerance);
                    if isscalar(dominantRole)
                        switch dominantRole
                            case 1
                                selectedID = lockedLexicographicCandidate( ...
                                    feasibleIDs, candidateK, candidateJ, ...
                                    candidateOmega, tolerance);
                            case 2
                                selectedID = lockedLexicographicCandidate( ...
                                    feasibleIDs, candidateP, candidateJ, ...
                                    candidateOmega, tolerance);
                            case 3
                                selectedID = lockedLexicographicCandidate( ...
                                    feasibleIDs, candidateF, candidateJ, ...
                                    candidateOmega, tolerance);
                        end
                    else
                        safeIDs = find(feasibleCandidate & ...
                            candidateP <= baseRisk.P + tolerance & ...
                            candidateF <= baseRisk.F + tolerance & ...
                            candidateJ < baseRisk.J - strictRiskTolerance);
                        selectedID = lockedLexicographicCandidate( ...
                            safeIDs, candidateJ, candidateP, ...
                            candidateF, tolerance);
                    end
                case 10 % Counterfactual normalized multi-objective selector
                    layerDenominator = max([baseRisk.K, baseRisk.P, ...
                        baseRisk.F], tolerance);
                    candidateComposite = inf(candidateCount, 1);
                    for candidateIndex = feasibleIDs(:).'
                        candidateRatios = [candidateK(candidateIndex), ...
                            candidateP(candidateIndex), ...
                            candidateF(candidateIndex)] ./ ...
                            layerDenominator;
                        if all(candidateRatios <= 1.05 + tolerance)
                            candidateComposite(candidateIndex) = ...
                                [0.20, 0.30, 0.50] * candidateRatios(:);
                        end
                    end
                    cappedIDs = find(isfinite(candidateComposite));
                    selectedID = lockedLexicographicCandidate( ...
                        cappedIDs, candidateComposite, candidateJ, ...
                        candidateP, tolerance);
                case 11 % Full three-graph roaming with six temporal slots
                    safeIDs = find(feasibleCandidate & ...
                        candidateP <= baseRisk.P + tolerance & ...
                        candidateF <= baseRisk.F + tolerance & ...
                        candidateJ < baseRisk.J - strictRiskTolerance);
                    selectedID = lockedLexicographicCandidate( ...
                        safeIDs, candidateJ, candidateP, ...
                        candidateF, tolerance);
                case 13 % Frozen three-graph with one pre-trigger capacity reserve
                    safeIDs = find(feasibleCandidate & ...
                        candidateP <= baseRisk.P + tolerance & ...
                        candidateF <= baseRisk.F + tolerance & ...
                        candidateJ < baseRisk.J - strictRiskTolerance);
                    selectedID = lockedLexicographicCandidate( ...
                        safeIDs, candidateJ, candidateP, ...
                        candidateF, tolerance);
                case 14 % Legacy within-run K/P/F feedback selector
                    safeIDs = find(feasibleCandidate & ...
                        candidateP <= baseRisk.P + tolerance & ...
                        candidateF <= baseRisk.F + tolerance & ...
                        candidateJ < baseRisk.J - strictRiskTolerance);
                    layerDenominator = max([baseRisk.K, baseRisk.P, ...
                        baseRisk.F], tolerance);
                    candidateComposite = inf(candidateCount, 1);
                    for candidateIndex = safeIDs(:).'
                        candidateRatios = [candidateK(candidateIndex), ...
                            candidateP(candidateIndex), ...
                            candidateF(candidateIndex)] ./ ...
                            layerDenominator;
                        candidateComposite(candidateIndex) = ...
                            adaptiveState.ViewWeights(:).' * candidateRatios(:);
                    end
                    selectedID = lockedLexicographicCandidate( ...
                        safeIDs, candidateComposite, candidateJ, ...
                        candidateP, tolerance);
                case 15 % Persistent K/P/F learner with bounded abstention
                    safeIDs = find(feasibleCandidate & ...
                        candidateP <= baseRisk.P + tolerance & ...
                        candidateF <= baseRisk.F + tolerance & ...
                        candidateJ < baseRisk.J - strictRiskTolerance & ...
                        candidateServiceSafe);
                    layerDenominator = max([baseRisk.K, baseRisk.P, ...
                        baseRisk.F], tolerance);
                    candidateRatioMatrix = [candidateK, candidateP, ...
                        candidateF] ./ layerDenominator;
                    candidateComposite = inf(candidateCount, 1);
                    for candidateIndex = safeIDs(:).'
                        candidateComposite(candidateIndex) = ...
                            adaptiveState.ViewWeights(:).' * ...
                            candidateRatioMatrix(candidateIndex, :).'+ ...
                            adaptiveState.CandidateBias(candidateIndex);
                    end
                    teacherID = 0;
                    if ~isempty(safeIDs)
                        teacherID = lockedLexicographicCandidate( ...
                            safeIDs, candidateCertifiedFailure, candidateJ, ...
                            candidateCertifiedServiceLoss, tolerance);
                    elseif any(feasibleCandidate)
                        serviceGuardRejectedCount = serviceGuardRejectedCount + 1;
                    end
                    if oracleMode
                        selectedID = teacherID;
                        if selectedID < 1
                            selectedID = NaN;
                        end
                    else
                        [selectedID, ~] = ...
                            Step24H_policy_state('select', adaptiveState, ...
                            candidateRatioMatrix, feasibleCandidate & ...
                            candidateP <= baseRisk.P + tolerance & ...
                            candidateF <= baseRisk.F + tolerance & ...
                            candidateServiceSafe, candidateJ, ...
                            baseRisk.J, strictRiskTolerance);
                    end
                    if ~isnan(selectedID) && teacherID >= 1
                        selectedCandidateID = selectedID;
                        feedbackDecisionCount = feedbackDecisionCount + 1;
                        feedbackTeacherActionID = teacherID;
                        counterfactualChosenObjective = serviceGuardObjective( ...
                            candidateCertifiedFailure(selectedID), ...
                            candidateJ(selectedID), ...
                            candidateCertifiedServiceLoss(selectedID), ...
                            nodeCount);
                        counterfactualBestObjective = serviceGuardObjective( ...
                            candidateCertifiedFailure(teacherID), ...
                            candidateJ(teacherID), ...
                            candidateCertifiedServiceLoss(teacherID), ...
                            nodeCount);
                        currentRegret = max(counterfactualChosenObjective - ...
                            counterfactualBestObjective, 0.0);
                        feedbackChosenObjectiveSum = ...
                            feedbackChosenObjectiveSum + counterfactualChosenObjective;
                        feedbackTeacherObjectiveSum = ...
                            feedbackTeacherObjectiveSum + counterfactualBestObjective;
                        feedbackRegretSum = feedbackRegretSum + currentRegret;
                        feedbackChosenFeatureSum = feedbackChosenFeatureSum + ...
                            currentRegret .* candidateRatioMatrix(selectedID, :);
                        feedbackTeacherFeatureSum = feedbackTeacherFeatureSum + ...
                            currentRegret .* candidateRatioMatrix(teacherID, :);
                        feedbackChosenActionID = selectedID;
                    end
                case 16 % Rhythmic strong-proton-group certificate teacher
                    safeIDs = find(feasibleCandidate & ...
                        candidateP <= baseRisk.P + tolerance & ...
                        candidateF <= baseRisk.F + tolerance & ...
                        candidateJ < baseRisk.J - strictRiskTolerance & ...
                        candidateServiceSafe);
                    selectedID = lockedLexicographicCandidate( ...
                        safeIDs, candidateCertifiedFailure, candidateJ, ...
                        candidateCertifiedServiceLoss, tolerance);
                otherwise
                    error('Unknown Step24I policy type.');
            end
        end

        if isnan(selectedID)
            abstentionCount = abstentionCount + 1;
            continue;
        end
        if policyType == 7 || policyType == 11 || policyType == 12 || ...
            policyType == 13 || policyType == 14 || policyType == 15 || ...
                policyType == 16 || policyType == 17 || policyType == 18
            safeAction = candidateP(selectedID) <= ...
                baseRisk.P + tolerance && ...
                candidateF(selectedID) <= baseRisk.F + tolerance && ...
                candidateJ(selectedID) < ...
                baseRisk.J - strictRiskTolerance;
            if serviceGuarded
                safeAction = safeAction && candidateServiceSafe(selectedID);
            end
            audit.UnsafeThreeGraphActionCount = ...
                audit.UnsafeThreeGraphActionCount + double(~safeAction);
            if serviceGuarded && ~candidateServiceSafe(selectedID)
                audit.ServiceCertificateViolationCount = ...
                    audit.ServiceCertificateViolationCount + 1;
            end
        end
        if policyType == 3
            audit.OmegaActionViolationCount = ...
                audit.OmegaActionViolationCount + double( ...
                candidateOmega(selectedID) >= ...
                baseOmega - strictRiskTolerance);
        end

        trialDemand = candidateDemand{selectedID};
        [moveAudit, actualBudget] = auditMirrorDemand( ...
            currentDemand, trialDemand, componentLabels, tolerance);
        audit = mergeMoveAudit(audit, moveAudit);
        if policyType == 13 || policyType == 14 || policyType == 15 || ...
                policyType == 16 || policyType == 17 || policyType == 18
            currentBudgetExcess = max(0, actualBudget - actionRoundBudget);
        else
            currentBudgetExcess = abs(actualBudget - roundBudget);
        end
        audit.MaximumRoundBudgetMismatch = max( ...
            audit.MaximumRoundBudgetMismatch, currentBudgetExcess);
        currentDemand = trialDemand;
        actionCount = actionCount + 1;
        usedBudget = usedBudget + actualBudget;
        if serviceGuarded
            selectedActionFraction = max(selectedActionFraction, ...
                actualBudget ./ max(roundBudget, eps));
            certifiedFailureFraction = candidateCertifiedFailure(selectedID);
            certifiedServiceLoss = candidateCertifiedServiceLoss(selectedID);
        end
        operatorReduction = operatorReduction + ...
            baseOmega - candidateOmega(selectedID);
    end

    finalAudit = auditMirrorDemand(originalDemand, currentDemand, ...
        zeros(nodeCount, 1), tolerance);
    audit.MaximumSymmetryMismatch = max(audit.MaximumSymmetryMismatch, ...
        finalAudit.SymmetryMismatch);
    audit.MaximumDiagonalMismatch = max(audit.MaximumDiagonalMismatch, ...
        finalAudit.DiagonalMismatch);
    audit.MinimumDemandEntry = min(audit.MinimumDemandEntry, ...
        finalAudit.MinimumEntry);
    audit.MaximumTotalODMismatch = max(audit.MaximumTotalODMismatch, ...
        finalAudit.TotalODMismatch);
    audit.MaximumNodeMarginMismatch = max( ...
        audit.MaximumNodeMarginMismatch, finalAudit.NodeMarginMismatch);
    audit.MaximumAdditionRemovalMismatch = max( ...
        audit.MaximumAdditionRemovalMismatch, ...
        finalAudit.AdditionRemovalMismatch);
    audit.MaximumCumulativeBudgetExcess = ...
        max(0, usedBudget - totalBudget);

    result = struct();
    result.TotalFailureCount = sum(finalFailureMask);
    result.FinalServedDemandFraction = servedDemand ./ originalTotalDemand;
    result.FinalLargestComponentFraction = ...
        largestComponentSize ./ nodeCount;
    result.PostTriggerRoundCount = postTriggerRoundCount;
    result.InitialFailureMask = logical(effectiveInitialFailureMask(:));
    result.InitialFailureCount = sum(effectiveInitialFailureMask);
    result.PreinitialShieldCandidateID = preinitialShieldCandidateID;
    result.PreinitialShieldBudget = preinitialShieldBudget;
    result.PreinitialShieldApplied = preinitialShieldApplied;
    result.FirstFailureMask = firstFailureMask;
    result.ActionCount = actionCount;
    result.UsedBudget = usedBudget;
    result.AbstentionCount = abstentionCount;
    result.OperatorReduction = operatorReduction;
    result.SelectedCandidateID = selectedCandidateID;
    result.SelectedActionFraction = selectedActionFraction;
    if feedbackDecisionCount > 0
        result.CounterfactualChosenObjective = ...
            feedbackChosenObjectiveSum ./ feedbackDecisionCount;
        result.CounterfactualBestObjective = ...
            feedbackTeacherObjectiveSum ./ feedbackDecisionCount;
    else
        result.CounterfactualChosenObjective = 1.0;
        result.CounterfactualBestObjective = 1.0;
    end
    result.FeedbackChosenFeature = feedbackChosenFeatureSum ./ ...
        max(feedbackRegretSum, eps);
    result.FeedbackTeacherFeature = feedbackTeacherFeatureSum ./ ...
        max(feedbackRegretSum, eps);
    result.FeedbackChosenActionID = feedbackChosenActionID;
    result.FeedbackTeacherActionID = feedbackTeacherActionID;
    result.FeedbackDecisionCount = feedbackDecisionCount;
    result.FeedbackRegret = max(result.CounterfactualChosenObjective - ...
        result.CounterfactualBestObjective, 0.0);
    result.CertifiedFailureFraction = certifiedFailureFraction;
    result.CertifiedServiceLoss = certifiedServiceLoss;
    result.ServiceGuardRejectedCount = serviceGuardRejectedCount;
    projectionAudit.TerminalSimulatorID = ...
        'deterministicCascadeCertificate';
    projectionAudit.TerminalCertificateEvaluationCount = ...
        audit.ServiceCertificateEvaluationCount;
    readCounts = [projectionAudit.KFeatureReadCount, ...
        projectionAudit.PFeatureReadCount, ...
        projectionAudit.FFeatureReadCount];
    projectionAudit.DisabledViewReadCount = ...
        sum(readCounts(~projectionAudit.ViewMask));
end

function [failureFraction, serviceLoss] = deterministicCascadeCertificate( ...
    adjacency, demand, capacity, activeMask, originalTotalDemand, tolerance)
% A causal, no-further-action certificate from the current event state.
% It is deliberately independent of the learned score and of future policy
% decisions: the candidate is applied once, then the deterministic cascade
% is allowed to finish with fixed capacity.
nodeCount = numel(activeMask);
active = logical(activeMask(:));
finalFailure = ~active;
capacity = double(capacity(:));
threshold = capacity + tolerance .* max(capacity, 1);
roundCount = 0;
while true
    [load, ~, ~, servedDemand] = step21_cascade_utils( ...
        'state_load', adjacency, demand, active);
    newlyFailed = active & load > threshold;
    if ~any(newlyFailed), break; end
    finalFailure(newlyFailed) = true;
    active(newlyFailed) = false;
    roundCount = roundCount + 1;
    assert(roundCount <= nodeCount, ...
        'Service certificate cascade exceeded the node count.');
end
failureFraction = sum(finalFailure) ./ nodeCount;
serviceLoss = 1 - servedDemand ./ max(originalTotalDemand, eps);
assert(isfinite(failureFraction) && isfinite(serviceLoss), ...
    'Service certificate produced a non-finite result.');
end

function objective = serviceGuardObjective(certifiedFailure, graphObjective, ...
    certifiedServiceLoss, nodeCount)
% Lexicographic teacher surrogate: failure dominates J, J dominates service.
% The squared denominators make the latter terms strictly smaller than one
% failure-count quantum for the fixed network size.
boundedJ = graphObjective ./ max(1 + abs(graphObjective), eps);
scale = max(nodeCount + 1, 2);
objective = certifiedFailure + boundedJ ./ scale.^2 + ...
    certifiedServiceLoss ./ scale.^3;
objective = double(objective);
assert(isfinite(objective), 'Service teacher objective is not finite.');
end

function pass = viewRiskGatePass(candidateRisk, baseRisk, viewMask, ...
    tolerance, strictRiskTolerance)
% Project the final controller's KPF-derived guard onto the active views.
% Terminal failure/service and feasibility guards are applied separately.
viewMask = logical(viewMask(:).');
pass = true;
if viewMask(2)
    pass = pass && candidateRisk.P <= baseRisk.P + tolerance;
end
if viewMask(3)
    pass = pass && candidateRisk.F <= baseRisk.F + tolerance;
end
if any(viewMask)
    pass = pass && candidateRisk.J < baseRisk.J - strictRiskTolerance;
end
end

function [risk, graphAudit] = threeGraphRisk(adjacency, ...
    physicalDistances, activeMask, currentDemand, baseDemandMatrices, ...
    forcingIndex, intactRoutingMatrix, forwardLinearIndex, capacity, ...
    targetGroupID, bundleLookup, bundleCount, riskFloor, ...
    horizonRounds, windowRounds, tolerance, psdTolerance, ...
    performEigenAudit, viewMask, functionalCurrentOnly)
    if nargin < 19 || isempty(viewMask)
        viewMask = [true, true, true];
    end
    if nargin < 20 || isempty(functionalCurrentOnly)
        functionalCurrentOnly = false;
    end
    currentLoad = step21_cascade_utils('state_load', adjacency, ...
        currentDemand, activeMask);
    referenceLoad = intactRoutingMatrix * ...
        currentDemand(forwardLinearIndex);
    if functionalCurrentOnly
        serviceDemandMatrices = reshape(currentDemand, ...
            size(currentDemand, 1), size(currentDemand, 2), 1);
    else
        serviceDemandMatrices = baseDemandMatrices;
        serviceDemandMatrices(:, :, forcingIndex) = currentDemand;
    end
    state = constructThreeGraphState(adjacency, physicalDistances, ...
        activeMask, currentLoad, capacity, referenceLoad, ...
        serviceDemandMatrices, targetGroupID, bundleLookup, bundleCount, ...
        riskFloor, horizonRounds, windowRounds, tolerance, psdTolerance, ...
        performEigenAudit, viewMask);

    xK = exp(-state.Tau ./ max(horizonRounds, eps));
    xP = max(currentLoad ./ max(capacity, eps) - riskFloor, 0) ./ ...
        max(1 - riskFloor, eps);
    xF = max(1 - state.FunctionalRetention, 0);
    kState = normalizeLayerState(xK);
    pState = normalizeLayerState(xP);
    fState = normalizeLayerState(xF);
    layerStates = {kState, pState, fState};
    x = zeros(0, 1);
    for viewIndex = find(viewMask(:)).'
        x = [x; layerStates{viewIndex}]; %#ok<AGROW>
    end
    if isempty(x)
        y = zeros(0, 1);
    else
        y = (eye(size(state.LSupra)) + state.LSupra) \ x;
    end
    risk = struct();
    risk.K = 0;
    risk.P = 0;
    risk.F = 0;
    if viewMask(1)
        risk.K = layerDiffusionEnergy(state.LK, kState);
    end
    if viewMask(2)
        risk.P = layerDiffusionEnergy(state.LP, pState);
    end
    if viewMask(3)
        risk.F = layerDiffusionEnergy(state.LF, fState);
    end
    risk.J = sum(y .^ 2);
    risk.CriticalNodeCount = numel(xK);
    graphAudit = state.Audit;
end

function state = constructThreeGraphState(adjacency, physicalDistances, ...
    activeMask, currentLoad, capacity, referenceLoad, demandMatrices, ...
    targetGroupID, bundleLookup, bundleCount, riskFloor, ...
    horizonRounds, windowRounds, tolerance, psdTolerance, ...
    performEigenAudit, viewMask)
    nodeCount = numel(activeMask);
    serviceCount = size(demandMatrices, 3);
    functionalCount = bundleCount * serviceCount;
    clock = step21_cascade_utils('clock_state', referenceLoad, ...
        currentLoad, capacity, activeMask, riskFloor, horizonRounds, ...
        windowRounds, tolerance);
    criticalNodeID = find(clock.AtRiskMask & ...
        isfinite(clock.TimeToThreshold));
    tau = clock.TimeToThreshold(criticalNodeID);
    criticalCount = numel(criticalNodeID);

    WK = zeros(criticalCount);
    if criticalCount >= 2
        timeDifference = abs(tau - tau.');
        distanceBlock = physicalDistances(criticalNodeID, criticalNodeID);
        WK = exp(-timeDifference ./ max(windowRounds, eps)) ./ ...
            (1 + distanceBlock);
        WK(~isfinite(WK)) = 0;
        WK(1:(criticalCount + 1):end) = 0;
    end

    stress = currentLoad ./ max(capacity, eps);
    activeAdjacency = adjacency & activeMask & activeMask.';
    WP = double(activeAdjacency) .* ...
        (1 + 0.5 .* (stress + stress.'));
    WP(1:(nodeCount + 1):end) = 0;

    [BPF, functionalRetention] = buildPhysicalFunctionalMapping( ...
        adjacency, activeMask, demandMatrices, targetGroupID, ...
        bundleLookup, bundleCount, tolerance);
    assert(size(BPF, 2) == functionalCount, ...
        'The Defense Step02 functional-node count changed.');
    WF = BPF.' * BPF;
    WF(1:(functionalCount + 1):end) = 0;

    BKP = zeros(criticalCount, nodeCount);
    if criticalCount > 0
        criticalWeight = exp(-tau ./ max(horizonRounds, eps));
        BKP(sub2ind(size(BKP), (1:criticalCount).', ...
            criticalNodeID)) = criticalWeight;
    end
    BKF = BKP * BPF;

    WK = meanPositiveScale(WK, tolerance);
    WP = meanPositiveScale(WP, tolerance);
    WF = meanPositiveScale(WF, tolerance);
    BKPScaled = meanPositiveScale(BKP, tolerance);
    BPFScaled = meanPositiveScale(BPF, tolerance);
    BKFScaled = meanPositiveScale(BKF, tolerance);
    LK = laplacianFromAdjacency(WK);
    LP = laplacianFromAdjacency(WP);
    LF = laplacianFromAdjacency(WF);
    WSupraFull = [WK, BKPScaled, BKFScaled; ...
        BKPScaled.', WP, BPFScaled; ...
        BKFScaled.', BPFScaled.', WF];
    WSupraFull = 0.5 .* (WSupraFull + WSupraFull.');
    WSupraFull(1:(size(WSupraFull, 1) + 1):end) = 0;
    kIndex = 1:criticalCount;
    pIndex = criticalCount + (1:nodeCount);
    fIndex = criticalCount + nodeCount + (1:functionalCount);
    viewIndices = {kIndex, pIndex, fIndex};
    activeIndex = zeros(1, 0);
    for viewIndex = find(viewMask(:)).'
        activeIndex = [activeIndex, viewIndices{viewIndex}]; %#ok<AGROW>
    end
    WSupra = WSupraFull(activeIndex, activeIndex);
    LSupra = laplacianFromAdjacency(WSupra);
    if all(viewMask)
        assert(isequaln(WSupra, WSupraFull), ...
            'Full-KPF projection changed the legacy supra adjacency.');
        auditAdjacencies = {WK, WP, WF, WSupra};
        auditLaplacians = {LK, LP, LF, LSupra};
    else
        auditAdjacencies = {WSupra};
        auditLaplacians = {LSupra};
        if viewMask(1)
            auditAdjacencies{end + 1} = WK;
            auditLaplacians{end + 1} = LK;
        end
        if viewMask(2)
            auditAdjacencies{end + 1} = WP;
            auditLaplacians{end + 1} = LP;
        end
        if viewMask(3)
            auditAdjacencies{end + 1} = WF;
            auditLaplacians{end + 1} = LF;
        end
    end
    projectedBKP = double(viewMask(1) && viewMask(2)) .* BKP;
    projectedBPF = double(viewMask(2) && viewMask(3)) .* BPF;
    projectedBKF = double(viewMask(1) && viewMask(3)) .* BKF;
    graphAudit = auditGraphMatrices(auditAdjacencies, ...
        auditLaplacians, {projectedBKP, projectedBPF, projectedBKF}, criticalCount, ...
        nodeCount, functionalCount, tolerance, psdTolerance, ...
        performEigenAudit);
    state = struct();
    state.Tau = tau;
    state.LK = LK;
    state.LP = LP;
    state.LF = LF;
    state.LSupra = LSupra;
    state.FunctionalRetention = functionalRetention;
    state.ViewMask = viewMask;
    state.Audit = graphAudit;
end

function [mapping, retention] = buildPhysicalFunctionalMapping( ...
    adjacency, activeMask, demandMatrices, targetGroupID, ...
    bundleLookup, bundleCount, tolerance)
    nodeCount = numel(activeMask);
    serviceCount = size(demandMatrices, 3);
    functionalCount = bundleCount * serviceCount;
    mapping = zeros(nodeCount, functionalCount);
    retention = zeros(functionalCount, 1);
    [~, fullPairSource, fullPairTarget] = ...
        step21_cascade_utils('build_routing', adjacency);
    [routeCatalog, activePairSource, activePairTarget] = ...
        activeRoutingCatalog(adjacency, activeMask);
    fullBundle = bundleLookup(sub2ind(size(bundleLookup), ...
        targetGroupID(fullPairSource), targetGroupID(fullPairTarget)));
    if isempty(activePairSource)
        activeBundle = zeros(0, 1);
    else
        activeBundle = bundleLookup(sub2ind(size(bundleLookup), ...
            targetGroupID(activePairSource), ...
            targetGroupID(activePairTarget)));
    end
    for serviceIndex = 1:serviceCount
        demand = demandMatrices(:, :, serviceIndex);
        fullDemand = demand(sub2ind(size(demand), ...
            fullPairSource, fullPairTarget));
        if isempty(activePairSource)
            activeDemand = zeros(0, 1);
        else
            activeDemand = demand(sub2ind(size(demand), ...
                activePairSource, activePairTarget));
        end
        for bundleIndex = 1:bundleCount
            functionalIndex = ...
                (serviceIndex - 1) * bundleCount + bundleIndex;
            totalDemand = sum(fullDemand(fullBundle == bundleIndex));
            activeIDs = find(activeBundle == bundleIndex);
            servedDemand = sum(activeDemand(activeIDs));
            retention(functionalIndex) = ...
                servedDemand ./ max(totalDemand, eps);
            if isempty(activeIDs), continue; end
            dependency = routeCatalog(:, activeIDs) * ...
                activeDemand(activeIDs);
            dependency(~activeMask) = 0;
            dependencyTotal = sum(dependency);
            if dependencyTotal > tolerance
                mapping(:, functionalIndex) = ...
                    dependency ./ dependencyTotal;
            end
        end
    end
end

function [lookup, bundleCount] = buildBundleLookup(groupID)
    groups = unique(groupID, 'sorted');
    assert(numel(groups) == 4, ...
        'Defense Step02 requires four functional OD groups.');
    lookup = zeros(max(groups));
    bundleCount = 0;
    for firstIndex = 1:numel(groups)
        for secondIndex = firstIndex:numel(groups)
            bundleCount = bundleCount + 1;
            firstGroup = groups(firstIndex);
            secondGroup = groups(secondIndex);
            lookup(firstGroup, secondGroup) = bundleCount;
            lookup(secondGroup, firstGroup) = bundleCount;
        end
    end
end

function scaled = meanPositiveScale(matrix, tolerance)
    positiveEntries = matrix(matrix > tolerance);
    if isempty(positiveEntries)
        scaled = matrix;
    else
        scaled = matrix ./ mean(positiveEntries);
    end
end

function laplacian = laplacianFromAdjacency(adjacency)
    adjacency = 0.5 .* (adjacency + adjacency.');
    if isempty(adjacency)
        laplacian = adjacency;
        return;
    end
    adjacency(1:(size(adjacency, 1) + 1):end) = 0;
    laplacian = diag(sum(adjacency, 2)) - adjacency;
end

function [density, connectedTripleCount, transitivity, erNullUpper, ...
    randomLike] = randomGraphSpatialCoherence(adjacency)
    adjacency = double(logical(adjacency) | logical(adjacency.'));
    nodeCount = size(adjacency, 1);
    adjacency(1:(nodeCount + 1):end) = 0;
    degree = sum(adjacency, 2);
    density = sum(adjacency, 'all') ./ ...
        max(nodeCount .* (nodeCount - 1), 1);
    connectedTripleCount = sum(degree .* (degree - 1), 'all') ./ 2;
    closedTripleCount = trace(adjacency * adjacency * adjacency) ./ 2;
    transitivity = closedTripleCount ./ max(connectedTripleCount, 1);
    erNullUpper = density + 2 .* sqrt(max( ...
        density .* (1 - density), 0) ./ max(connectedTripleCount, 1));
    randomLike = transitivity <= erNullUpper;
end

function state = normalizeLayerState(state)
    state = double(state(:));
    if isempty(state), return; end
    state = state ./ sqrt(numel(state));
end

function energy = layerDiffusionEnergy(laplacian, state)
    if isempty(state)
        energy = 0;
        return;
    end
    diffused = (eye(size(laplacian)) + laplacian) \ state;
    energy = sum(diffused .^ 2);
end

function audit = auditGraphMatrices(adjacencies, laplacians, mappings, ...
    criticalCount, physicalCount, functionalCount, tolerance, ...
    psdTolerance, performEigenAudit)
    audit = struct();
    audit.MaximumAdjacencySymmetryMismatch = 0;
    audit.MaximumAdjacencyDiagonalMismatch = 0;
    audit.MinimumAdjacencyEntry = inf;
    audit.MaximumLaplacianSymmetryMismatch = 0;
    audit.MaximumLaplacianRowSumMismatch = 0;
    audit.MinimumLaplacianEigenvalue = 0;
    for matrixIndex = 1:numel(adjacencies)
        W = adjacencies{matrixIndex};
        L = laplacians{matrixIndex};
        if isempty(W)
            minimumW = 0;
            diagonalMismatch = 0;
        else
            minimumW = min(W, [], 'all');
            diagonalMismatch = max(abs(diag(W)));
        end
        audit.MaximumAdjacencySymmetryMismatch = max( ...
            audit.MaximumAdjacencySymmetryMismatch, ...
            maximumAbsolute(W - W.'));
        audit.MaximumAdjacencyDiagonalMismatch = max( ...
            audit.MaximumAdjacencyDiagonalMismatch, diagonalMismatch);
        audit.MinimumAdjacencyEntry = min( ...
            audit.MinimumAdjacencyEntry, minimumW);
        audit.MaximumLaplacianSymmetryMismatch = max( ...
            audit.MaximumLaplacianSymmetryMismatch, ...
            maximumAbsolute(L - L.'));
        audit.MaximumLaplacianRowSumMismatch = max( ...
            audit.MaximumLaplacianRowSumMismatch, ...
            maximumAbsolute(sum(L, 2)));
        if performEigenAudit && ~isempty(L)
            minimumEigenvalue = min(eig(0.5 .* (L + L.')));
            audit.MinimumLaplacianEigenvalue = min( ...
                audit.MinimumLaplacianEigenvalue, minimumEigenvalue);
        end
    end
    allMappingEntries = vertcat(mappings{1}(:), mappings{2}(:), ...
        mappings{3}(:));
    audit.MinimumMappingEntry = min(allMappingEntries);
    audit.MappingDimensionViolationCount = double( ...
        ~isequal(size(mappings{1}), [criticalCount, physicalCount]) || ...
        ~isequal(size(mappings{2}), [physicalCount, functionalCount]) || ...
        ~isequal(size(mappings{3}), [criticalCount, functionalCount]));
    assert(audit.MinimumLaplacianEigenvalue >= -100 .* psdTolerance, ...
        'A Defense Step02 Laplacian is materially indefinite.');
    assert(audit.MinimumMappingEntry >= -100 .* tolerance, ...
        'A Defense Step02 cross-layer mapping became negative.');
end

function audit = mergeGraphAudit(audit, graphAudit)
    audit.MaximumGraphAdjacencySymmetryMismatch = max( ...
        audit.MaximumGraphAdjacencySymmetryMismatch, ...
        graphAudit.MaximumAdjacencySymmetryMismatch);
    audit.MaximumGraphAdjacencyDiagonalMismatch = max( ...
        audit.MaximumGraphAdjacencyDiagonalMismatch, ...
        graphAudit.MaximumAdjacencyDiagonalMismatch);
    audit.MinimumGraphAdjacencyEntry = min( ...
        audit.MinimumGraphAdjacencyEntry, ...
        graphAudit.MinimumAdjacencyEntry);
    audit.MaximumGraphLaplacianSymmetryMismatch = max( ...
        audit.MaximumGraphLaplacianSymmetryMismatch, ...
        graphAudit.MaximumLaplacianSymmetryMismatch);
    audit.MaximumGraphLaplacianRowSumMismatch = max( ...
        audit.MaximumGraphLaplacianRowSumMismatch, ...
        graphAudit.MaximumLaplacianRowSumMismatch);
    audit.MinimumGraphLaplacianEigenvalue = min( ...
        audit.MinimumGraphLaplacianEigenvalue, ...
        graphAudit.MinimumLaplacianEigenvalue);
    audit.MinimumGraphMappingEntry = min( ...
        audit.MinimumGraphMappingEntry, graphAudit.MinimumMappingEntry);
    audit.GraphMappingDimensionViolationCount = ...
        audit.GraphMappingDimensionViolationCount + ...
        graphAudit.MappingDimensionViolationCount;
end

function serviceLoads = currentServiceLoads(adjacency, ...
    baseDemandMatrices, forcingIndex, currentDemand, activeMask, currentOnly)
    if nargin < 6 || isempty(currentOnly)
        currentOnly = false;
    end
    if currentOnly
        serviceLoads = step21_cascade_utils('state_load', adjacency, ...
            currentDemand, activeMask);
        serviceLoads = serviceLoads(:);
        return;
    end
    nodeCount = size(adjacency, 1);
    forcingCount = size(baseDemandMatrices, 3);
    serviceLoads = zeros(nodeCount, forcingCount);
    for serviceIndex = 1:forcingCount
        if serviceIndex == forcingIndex
            demand = currentDemand;
        else
            demand = baseDemandMatrices(:, :, serviceIndex);
        end
        serviceLoads(:, serviceIndex) = step21_cascade_utils( ...
            'state_load', adjacency, demand, activeMask);
    end
end

function [trialCapacity, selectedID, certifiedFailure, ...
    certifiedService, actualBudget, feasible, audit, projectionAudit] = ...
    selectPreinitialImpactShield(adjacency, physicalDistances, ...
    triggerDemand, neutralDemand, intactRoutingMatrix, forwardLinearIndex, ...
    capacityState, originalTotalDemand, totalBudget, budgetFractions, ...
    maximumNodeCount, targetGroupID, bundleLookup, bundleCount, riskFloor, ...
    horizonRounds, windowRounds, tolerance, strictRiskTolerance, psdTolerance, ...
    viewMask, diagnosticFeaturePermutation)
% The selector is causally restricted to the intact neutral demand and the
% observed trigger demand. No later forcing index or family label is passed.
    audit = emptyRollingAudit();
    projectionAudit = initializeProjectionAudit(viewMask);
    trialCapacity = capacityState;
    selectedID = 0;
    certifiedFailure = NaN;
    certifiedService = NaN;
    actualBudget = 0.0;
    feasible = false;
    nodeCount = numel(capacityState);
    if ~exist('diagnosticFeaturePermutation', 'var') || ...
            isempty(diagnosticFeaturePermutation)
        diagnosticFeaturePermutation = (1:nodeCount).';
    end
    allActive = true(nodeCount, 1);
    neutralLoad = step21_cascade_utils('state_load', adjacency, ...
        neutralDemand, allActive);
    triggerLoad = step21_cascade_utils('state_load', adjacency, ...
        triggerDemand, allActive);
    neutralReferenceLoad = intactRoutingMatrix * ...
        neutralDemand(forwardLinearIndex);
    clock = step21_cascade_utils('clock_state', neutralReferenceLoad, ...
        triggerLoad, capacityState, allActive, riskFloor, horizonRounds, ...
        windowRounds, tolerance);
    if viewMask(3)
        triggerServicePressure = sum(triggerDemand, 2) + ...
            sum(triggerDemand, 1).';
        projectionAudit.FFeatureReadCount = ...
            projectionAudit.FFeatureReadCount + 1;
    else
        triggerServicePressure = zeros(nodeCount, 1);
    end
    if viewMask(2)
        [graphDensity, connectedTripleCount, globalTransitivity, ...
            erNullUpper, randomLike] = randomGraphSpatialCoherence(adjacency);
        [repeatDensity, repeatTripleCount, repeatTransitivity, ...
            repeatERNullUpper, repeatRandomLike] = ...
            randomGraphSpatialCoherence(adjacency);
        audit.TopologyCoherenceEvaluationCount = 1;
        audit.RandomLikeEvaluationCount = double(randomLike);
        audit.TopologyCoherenceReproducibilityMismatchCount = double( ...
            abs(graphDensity - repeatDensity) > tolerance || ...
            connectedTripleCount ~= repeatTripleCount || ...
            abs(globalTransitivity - repeatTransitivity) > tolerance || ...
            abs(erNullUpper - repeatERNullUpper) > tolerance || ...
            randomLike ~= repeatRandomLike);
        projectionAudit.PFeatureReadCount = ...
            projectionAudit.PFeatureReadCount + 1;
    else
        randomLike = false;
    end

    [capacityBank, bankFeasible, candidateBudget, bankProjectionAudit] = ...
        buildPreinitialImpactShieldBankByMask(adjacency, capacityState, allActive, ...
        neutralLoad, triggerLoad, triggerServicePressure, clock, ...
        totalBudget, budgetFractions, maximumNodeCount, riskFloor, tolerance, ...
        viewMask, diagnosticFeaturePermutation);
    projectionAudit = mergeProjectionAudit( ...
        projectionAudit, bankProjectionAudit);
    [repeatedBank, repeatedFeasible, repeatedBudget] = ...
        buildPreinitialImpactShieldBankByMask(adjacency, capacityState, allActive, ...
        neutralLoad, triggerLoad, triggerServicePressure, clock, ...
        totalBudget, budgetFractions, maximumNodeCount, riskFloor, tolerance, ...
        viewMask, diagnosticFeaturePermutation);
    audit.CandidateReproducibilityMismatchCount = double( ...
        ~isequal(bankFeasible, repeatedFeasible) || ...
        maximumAbsolute(capacityBank - repeatedBank) > tolerance || ...
        maximumAbsolute(candidateBudget - repeatedBudget) > tolerance);
    if ~any(bankFeasible)
        return;
    end

    triggerOnlyDemandMatrices = cat(3, neutralDemand, triggerDemand);
    triggerOnlyIndex = 2;
    [baseFailure, baseService] = deterministicCascadeCertificate( ...
        adjacency, triggerDemand, capacityState, allActive, ...
        originalTotalDemand, tolerance);
    audit.ServiceCertificateEvaluationCount = ...
        audit.ServiceCertificateEvaluationCount + 1;
    [baseRisk, graphAudit] = threeGraphRisk(adjacency, physicalDistances, ...
        allActive, triggerDemand, triggerOnlyDemandMatrices, ...
        triggerOnlyIndex, intactRoutingMatrix, forwardLinearIndex, ...
        capacityState, targetGroupID, bundleLookup, bundleCount, riskFloor, ...
        horizonRounds, windowRounds, tolerance, psdTolerance, false, viewMask);
    audit = mergeGraphAudit(audit, graphAudit);

    candidateCount = size(capacityBank, 2);
    candidateFailure = inf(candidateCount, 1);
    candidateService = inf(candidateCount, 1);
    candidateJ = inf(candidateCount, 1);
    candidateP = inf(candidateCount, 1);
    candidateF = inf(candidateCount, 1);
    safe = false(candidateCount, 1);
    for candidateID = find(bankFeasible(:)).'
        currentCapacity = capacityBank(:, candidateID);
        [candidateFailure(candidateID), candidateService(candidateID)] = ...
            deterministicCascadeCertificate(adjacency, triggerDemand, ...
            currentCapacity, allActive, originalTotalDemand, tolerance);
        audit.ServiceCertificateEvaluationCount = ...
            audit.ServiceCertificateEvaluationCount + 1;
        audit.MaximumServiceCertificateExcess = max( ...
            audit.MaximumServiceCertificateExcess, ...
            candidateService(candidateID) - baseService);
        [candidateRisk, graphAudit] = threeGraphRisk(adjacency, ...
            physicalDistances, allActive, triggerDemand, ...
            triggerOnlyDemandMatrices, triggerOnlyIndex, intactRoutingMatrix, ...
            forwardLinearIndex, currentCapacity, targetGroupID, bundleLookup, ...
            bundleCount, riskFloor, horizonRounds, windowRounds, tolerance, ...
            psdTolerance, false, viewMask);
        audit = mergeGraphAudit(audit, graphAudit);
        candidateJ(candidateID) = candidateRisk.J;
        candidateP(candidateID) = candidateRisk.P;
        candidateF(candidateID) = candidateRisk.F;
        safe(candidateID) = viewRiskGatePass(candidateRisk, baseRisk, ...
            viewMask, tolerance, strictRiskTolerance) && ...
            candidateFailure(candidateID) <= baseFailure + tolerance && ...
            candidateService(candidateID) <= baseService + tolerance;
        audit.RejectedUnsafeThreeGraphTrialCount = ...
            audit.RejectedUnsafeThreeGraphTrialCount + ...
            double(~safe(candidateID));
    end
    spatialViewOneCandidateIDs = (1:5:candidateCount).';
    safeSpatialViewOneBeforeGate = safe(spatialViewOneCandidateIDs);
    if randomLike
        safe(spatialViewOneCandidateIDs) = false;
        audit.FilteredSpatialViewOneCandidateCount = ...
            sum(safeSpatialViewOneBeforeGate);
    end
    safeIDs = find(safe);
    if isempty(safeIDs)
        return;
    end
    certificateBand = 1 ./ nodeCount;
    bestService = min(candidateService(safeIDs));
    serviceEquivalentIDs = safeIDs(candidateService(safeIDs) <= ...
        bestService + certificateBand + tolerance);
    bestFailure = min(candidateFailure(serviceEquivalentIDs));
    certificateEquivalentIDs = serviceEquivalentIDs( ...
        candidateFailure(serviceEquivalentIDs) <= ...
        bestFailure + certificateBand + tolerance);
    minimumFrontBudget = min(candidateBudget(certificateEquivalentIDs));
    reserveIDs = certificateEquivalentIDs( ...
        candidateBudget(certificateEquivalentIDs) <= ...
        minimumFrontBudget + tolerance);
    selectedID = lockedLexicographicCandidate(reserveIDs, candidateService, ...
        candidateFailure, candidateJ, tolerance);
    selectedSpatialView = mod(selectedID - 1, 5) + 1;
    audit.SpatialViewOneSelectionViolationCount = double( ...
        randomLike && selectedSpatialView == 1);
    trialCapacity = capacityBank(:, selectedID);
    certifiedFailure = candidateFailure(selectedID);
    certifiedService = candidateService(selectedID);
    actualBudget = sum(trialCapacity - capacityState);
    audit.MaximumRoundBudgetMismatch = max(0, ...
        abs(actualBudget - candidateBudget(selectedID)));
    audit.ServiceCertificateViolationCount = double( ...
        certifiedFailure > baseFailure + tolerance || ...
        certifiedService > baseService + tolerance);
    audit.PreTriggerServiceCertificateViolationCount = ...
        audit.ServiceCertificateViolationCount;
    audit.UnsafeThreeGraphActionCount = double(~safe(selectedID));

    [repeatFailure, repeatService] = deterministicCascadeCertificate( ...
        adjacency, triggerDemand, trialCapacity, allActive, ...
        originalTotalDemand, tolerance);
    [repeatRisk, repeatGraphAudit] = threeGraphRisk(adjacency, ...
        physicalDistances, allActive, triggerDemand, ...
        triggerOnlyDemandMatrices, triggerOnlyIndex, intactRoutingMatrix, ...
        forwardLinearIndex, trialCapacity, targetGroupID, bundleLookup, ...
        bundleCount, riskFloor, horizonRounds, windowRounds, tolerance, ...
        psdTolerance, false, viewMask);
    audit = mergeGraphAudit(audit, repeatGraphAudit);
    audit.ServiceCertificateEvaluationCount = ...
        audit.ServiceCertificateEvaluationCount + 1;
    audit.ServiceCertificateReproducibilityMismatchCount = double( ...
        abs(repeatFailure - certifiedFailure) > tolerance || ...
        abs(repeatService - certifiedService) > tolerance);
    audit.GraphRiskReproducibilityMismatchCount = double( ...
        abs(repeatRisk.P - candidateP(selectedID)) > tolerance || ...
        abs(repeatRisk.F - candidateF(selectedID)) > tolerance || ...
        abs(repeatRisk.J - candidateJ(selectedID)) > tolerance);
    feasible = true;
end

function [capacityBank, feasible, candidateBudget] = ...
    buildPreinitialImpactShieldBank(adjacency, capacityState, activeMask, ...
    neutralLoad, triggerLoad, triggerServicePressure, clock, totalBudget, ...
    budgetFractions, maximumNodeCount, riskFloor, tolerance)
    spatialViewCount = 5;
    candidateCount = numel(budgetFractions) .* spatialViewCount;
    nodeCount = numel(capacityState);
    capacityBank = repmat(double(capacityState(:)), 1, candidateCount);
    feasible = false(candidateCount, 1);
    candidateBudget = zeros(candidateCount, 1);
    activeIDs = find(activeMask);
    if isempty(activeIDs) || totalBudget <= tolerance
        return;
    end

    referenceScore = normalizePositive(neutralLoad, activeMask, tolerance);
    stressScore = normalizePositive(max(triggerLoad ./ ...
        max(capacityState, tolerance) - riskFloor, 0), activeMask, tolerance);
    serviceScore = normalizePositive(triggerServicePressure, ...
        activeMask, tolerance);
    overloadScore = normalizePositive(max(triggerLoad - capacityState, 0), ...
        activeMask, tolerance);
    finiteClock = activeMask & isfinite(clock.TimeToThreshold);
    projectedUrgency = zeros(nodeCount, 1);
    if any(finiteClock)
        velocityScore = normalizePositive(max(clock.Velocity, 0), ...
            finiteClock, tolerance);
        projectedUrgency(finiteClock) = exp(-max( ...
            clock.TimeToThreshold(finiteClock), 0) ./ 3.0) .* ...
            (1 + velocityScore(finiteClock));
    end
    urgencyScore = overloadScore + projectedUrgency;
    urgencyScore = normalizePositive(urgencyScore, activeMask, tolerance);
    impactScore = (0.25 + urgencyScore) .* (1 + referenceScore) .* ...
        (1 + stressScore) .* (1 + serviceScore);
    impactScore(~activeMask) = 0;
    [~, seedOrder] = sortrows([-impactScore(activeIDs), ...
        double(activeIDs)], [1, 2]);
    seedID = activeIDs(seedOrder(1));
    graphDistance = graphDistanceFromSeed(adjacency, seedID, activeMask);
    localizedScore = impactScore ./ (1 + min(graphDistance, nodeCount));
    localizedScore(~activeMask) = 0;
    scoreBank = [urgencyScore, referenceScore, serviceScore, ...
        impactScore, localizedScore];
    tau = clock.TimeToThreshold(:);

    for budgetIndex = 1:numel(budgetFractions)
        currentBudget = totalBudget .* budgetFractions(budgetIndex);
        for viewIndex = 1:spatialViewCount
            candidateID = (budgetIndex - 1) .* spatialViewCount + viewIndex;
            candidateBudget(candidateID) = currentBudget;
            scores = scoreBank(:, viewIndex);
            if viewIndex == 5
                orderTable = table(graphDistance(activeIDs), ...
                    -scores(activeIDs), double(activeIDs), ...
                    'VariableNames', {'Distance','NegativeScore','Node'});
                orderTable = sortrows(orderTable, ...
                    {'Distance','NegativeScore','Node'});
            else
                orderTable = table(-scores(activeIDs), tau(activeIDs), ...
                    double(activeIDs), 'VariableNames', ...
                    {'NegativeScore','Time','Node'});
                orderTable = sortrows(orderTable, ...
                    {'NegativeScore','Time','Node'});
            end
            selectedCount = min(maximumNodeCount, height(orderTable));
            selectedIDs = orderTable.Node(1:selectedCount);
            weights = max(scores(selectedIDs), tolerance);
            weights = weights ./ sum(weights);
            capacityBank(selectedIDs, candidateID) = ...
                capacityBank(selectedIDs, candidateID) + ...
                currentBudget .* weights;
            feasible(candidateID) = all(isfinite( ...
                capacityBank(:, candidateID))) && ...
                all(capacityBank(:, candidateID) >= ...
                capacityState(:) - tolerance) && ...
                abs(sum(capacityBank(:, candidateID) - capacityState(:)) - ...
                currentBudget) <= 100 * tolerance;
        end
    end
end

function [capacityBank, feasible, candidateBudget, projectionAudit] = ...
    buildPreinitialImpactShieldBankByMask(adjacency, capacityState, ...
    activeMask, neutralLoad, triggerLoad, triggerServicePressure, clock, ...
    totalBudget, budgetFractions, maximumNodeCount, riskFloor, tolerance, ...
    viewMask, diagnosticFeaturePermutation)
projectionAudit = initializeProjectionAudit(viewMask);
if all(viewMask)
    [capacityBank, feasible, candidateBudget] = ...
        buildPreinitialImpactShieldBank(adjacency, capacityState, activeMask, ...
        neutralLoad, triggerLoad, triggerServicePressure, clock, totalBudget, ...
        budgetFractions, maximumNodeCount, riskFloor, tolerance);
    projectionAudit.KFeatureReadCount = 1;
    projectionAudit.PFeatureReadCount = 1;
    projectionAudit.FFeatureReadCount = 1;
    projectionAudit.CandidateInstantiationCount = size(capacityBank, 2);
    return;
end

spatialViewCount = 5;
candidateCount = numel(budgetFractions) .* spatialViewCount;
nodeCount = numel(capacityState);
capacityBank = repmat(double(capacityState(:)), 1, candidateCount);
feasible = false(candidateCount, 1);
candidateBudget = zeros(candidateCount, 1);
activeIDs = find(activeMask);
if isempty(activeIDs) || totalBudget <= tolerance
    return;
end

kScore = zeros(nodeCount, 1);
pReference = zeros(nodeCount, 1);
pStress = zeros(nodeCount, 1);
fScore = zeros(nodeCount, 1);
tau = inf(nodeCount, 1);
if viewMask(1)
    finiteClock = activeMask & isfinite(clock.TimeToThreshold);
    if any(finiteClock)
        velocityScore = normalizePositive(max(clock.Velocity, 0), ...
            finiteClock, tolerance);
        kScore(finiteClock) = exp(-max( ...
            clock.TimeToThreshold(finiteClock), 0) ./ 3.0) .* ...
            (1 + velocityScore(finiteClock));
        tau = clock.TimeToThreshold(:);
    end
    kScore = normalizePositive(kScore, activeMask, tolerance);
    projectionAudit.KFeatureReadCount = 1;
end
if viewMask(2)
    pReference = normalizePositive(neutralLoad, activeMask, tolerance);
    pStress = normalizePositive(max(triggerLoad ./ ...
        max(capacityState, tolerance) - riskFloor, 0), activeMask, tolerance);
    projectionAudit.PFeatureReadCount = 1;
end
if viewMask(3)
    fScore = normalizePositive(triggerServicePressure, activeMask, tolerance);
    projectionAudit.FFeatureReadCount = 1;
end
kScore = kScore(diagnosticFeaturePermutation);
pReference = pReference(diagnosticFeaturePermutation);
pStress = pStress(diagnosticFeaturePermutation);
fScore = fScore(diagnosticFeaturePermutation);

pScore = normalizePositive(pReference + pStress, activeMask, tolerance);
combinedScore = normalizePositive(kScore + pScore + fScore, ...
    activeMask, tolerance);
if ~any(viewMask)
    combinedScore(activeMask) = 1;
end
scoreBank = [kScore, pScore, fScore, combinedScore, combinedScore];
for scoreIndex = 1:spatialViewCount
    if max(scoreBank(activeMask, scoreIndex), [], 'all') <= tolerance
        scoreBank(activeMask, scoreIndex) = combinedScore(activeMask);
    end
end

graphDistance = inf(nodeCount, 1);
if viewMask(2)
    [~, seedOrder] = sortrows([-combinedScore(activeIDs), ...
        double(activeIDs)], [1, 2]);
    seedID = activeIDs(seedOrder(1));
    graphDistance = graphDistanceFromSeed(adjacency, seedID, activeMask);
    scoreBank(:, 5) = combinedScore ./ ...
        (1 + min(graphDistance, nodeCount));
end

for budgetIndex = 1:numel(budgetFractions)
    currentBudget = totalBudget .* budgetFractions(budgetIndex);
    for spatialIndex = 1:spatialViewCount
        candidateID = (budgetIndex - 1) .* spatialViewCount + spatialIndex;
        candidateBudget(candidateID) = currentBudget;
        scores = scoreBank(:, spatialIndex);
        if viewMask(2) && spatialIndex == 5
            orderTable = table(graphDistance(activeIDs), ...
                -scores(activeIDs), double(activeIDs), ...
                'VariableNames', {'Distance','NegativeScore','Node'});
            orderTable = sortrows(orderTable, ...
                {'Distance','NegativeScore','Node'});
        elseif viewMask(1)
            orderTable = table(-scores(activeIDs), tau(activeIDs), ...
                double(activeIDs), 'VariableNames', ...
                {'NegativeScore','Time','Node'});
            orderTable = sortrows(orderTable, ...
                {'NegativeScore','Time','Node'});
        else
            orderTable = table(-scores(activeIDs), double(activeIDs), ...
                'VariableNames', {'NegativeScore','Node'});
            orderTable = sortrows(orderTable, {'NegativeScore','Node'});
        end
        orderedIDs = orderTable.Node;
        if ~any(viewMask)
            neutralOffset = mod((spatialIndex - 1) .* ...
                ceil(numel(orderedIDs) ./ spatialViewCount), numel(orderedIDs));
            orderedIDs = circshift(orderedIDs, -neutralOffset);
        end
        selectedCount = min(maximumNodeCount, numel(orderedIDs));
        selectedIDs = orderedIDs(1:selectedCount);
        weights = max(scores(selectedIDs), tolerance);
        weights = weights ./ sum(weights);
        capacityBank(selectedIDs, candidateID) = ...
            capacityBank(selectedIDs, candidateID) + currentBudget .* weights;
        feasible(candidateID) = all(isfinite(capacityBank(:, candidateID))) && ...
            all(capacityBank(:, candidateID) >= capacityState(:) - tolerance) && ...
            abs(sum(capacityBank(:, candidateID) - capacityState(:)) - ...
            currentBudget) <= 100 .* tolerance;
    end
end
projectionAudit.CandidateInstantiationCount = candidateCount;
projectionAudit.NeutralCandidateInstantiationCount = ...
    double(~any(viewMask)) .* candidateCount;
end

function [trialCapacity, selectedID, certifiedFailure, ...
    certifiedService, feasible, audit] = ...
    selectAttackImpactPretriggerCapacity(adjacency, physicalDistances, ...
    baseDemandMatrices, forcingIndex, intactRoutingMatrix, ...
    forwardLinearIndex, currentDemand, capacityState, activeMask, ...
    originalTotalDemand, referenceLoad, currentLoad, clock, budget, ...
    maximumNodeCount, targetGroupID, bundleLookup, bundleCount, ...
    riskFloor, horizonRounds, windowRounds, tolerance, ...
    strictRiskTolerance, psdTolerance)
% Restore the historical max-load/localized attack view using pre-action
% state only. Defended outcomes and attack-family labels never enter the bank.
    audit = emptyRollingAudit();
    trialCapacity = capacityState;
    selectedID = 0;
    certifiedFailure = NaN;
    certifiedService = NaN;
    feasible = false;
    serviceLoads = currentServiceLoads(adjacency, baseDemandMatrices, ...
        forcingIndex, currentDemand, activeMask);
    [capacityBank, bankFeasible] = buildAttackImpactPretriggerBank( ...
        adjacency, capacityState, activeMask, referenceLoad, currentLoad, ...
        serviceLoads, clock, budget, maximumNodeCount, riskFloor, tolerance);
    [repeatedBank, repeatedFeasible] = buildAttackImpactPretriggerBank( ...
        adjacency, capacityState, activeMask, referenceLoad, currentLoad, ...
        serviceLoads, clock, budget, maximumNodeCount, riskFloor, tolerance);
    audit.CandidateReproducibilityMismatchCount = ...
        double(~isequal(bankFeasible, repeatedFeasible) || ...
        maximumAbsolute(capacityBank - repeatedBank) > tolerance);
    if ~any(bankFeasible)
        return;
    end

    [baseFailure, baseService] = deterministicCascadeCertificate( ...
        adjacency, currentDemand, capacityState, activeMask, ...
        originalTotalDemand, tolerance);
    audit.ServiceCertificateEvaluationCount = ...
        audit.ServiceCertificateEvaluationCount + 1;
    [baseRisk, graphAudit] = threeGraphRisk(adjacency, ...
        physicalDistances, activeMask, currentDemand, baseDemandMatrices, ...
        forcingIndex, intactRoutingMatrix, forwardLinearIndex, ...
        capacityState, targetGroupID, bundleLookup, bundleCount, ...
        riskFloor, horizonRounds, windowRounds, tolerance, ...
        psdTolerance, false);
    audit = mergeGraphAudit(audit, graphAudit);

    candidateCount = size(capacityBank, 2);
    candidateFailure = inf(candidateCount, 1);
    candidateService = inf(candidateCount, 1);
    candidateJ = inf(candidateCount, 1);
    safe = false(candidateCount, 1);
    for candidateID = find(bankFeasible(:)).'
        currentCapacity = capacityBank(:, candidateID);
        [candidateFailure(candidateID), candidateService(candidateID)] = ...
            deterministicCascadeCertificate(adjacency, currentDemand, ...
            currentCapacity, activeMask, originalTotalDemand, tolerance);
        audit.ServiceCertificateEvaluationCount = ...
            audit.ServiceCertificateEvaluationCount + 1;
        audit.MaximumServiceCertificateExcess = max( ...
            audit.MaximumServiceCertificateExcess, ...
            candidateService(candidateID) - baseService);
        [candidateRisk, graphAudit] = threeGraphRisk(adjacency, ...
            physicalDistances, activeMask, currentDemand, ...
            baseDemandMatrices, forcingIndex, intactRoutingMatrix, ...
            forwardLinearIndex, currentCapacity, targetGroupID, ...
            bundleLookup, bundleCount, riskFloor, horizonRounds, ...
            windowRounds, tolerance, psdTolerance, false);
        audit = mergeGraphAudit(audit, graphAudit);
        candidateJ(candidateID) = candidateRisk.J;
        safe(candidateID) = candidateRisk.P <= baseRisk.P + tolerance && ...
            candidateRisk.F <= baseRisk.F + tolerance && ...
            candidateRisk.J < baseRisk.J - strictRiskTolerance && ...
            candidateFailure(candidateID) <= baseFailure + tolerance && ...
            candidateService(candidateID) <= baseService + tolerance;
        audit.RejectedUnsafeThreeGraphTrialCount = ...
            audit.RejectedUnsafeThreeGraphTrialCount + ...
            double(~safe(candidateID));
    end
    safeIDs = find(safe);
    if isempty(safeIDs)
        return;
    end
    failureDenominator = max(baseFailure, 1 ./ numel(capacityState));
    serviceDenominator = max(baseService, 1 ./ numel(capacityState));
    normalizedFailure = candidateFailure ./ failureDenominator;
    normalizedService = candidateService ./ serviceDenominator;
    selectedID = lockedLexicographicCandidate(safeIDs, ...
        normalizedService, normalizedFailure, candidateJ, tolerance);
    trialCapacity = capacityBank(:, selectedID);
    certifiedFailure = candidateFailure(selectedID);
    certifiedService = candidateService(selectedID);
    actualBudget = sum(trialCapacity - capacityState);
    audit.MaximumRoundBudgetMismatch = max(0, abs(actualBudget - budget));
    audit.ServiceCertificateViolationCount = double( ...
        certifiedFailure > baseFailure + tolerance || ...
        certifiedService > baseService + tolerance);
    audit.PreTriggerServiceCertificateViolationCount = ...
        audit.ServiceCertificateViolationCount;
    audit.UnsafeThreeGraphActionCount = double(~safe(selectedID));
    feasible = true;
end

function [capacityBank, feasible] = buildAttackImpactPretriggerBank( ...
    adjacency, capacityState, activeMask, referenceLoad, currentLoad, ...
    serviceLoads, clock, budget, maximumNodeCount, riskFloor, tolerance)
    candidateCount = 5;
    nodeCount = numel(capacityState);
    capacityBank = repmat(double(capacityState(:)), 1, candidateCount);
    feasible = false(candidateCount, 1);
    urgentMask = activeMask & clock.AtRiskMask & ...
        isfinite(clock.TimeToThreshold);
    urgentIDs = find(urgentMask);
    activeIDs = find(activeMask);
    if isempty(urgentIDs) || isempty(activeIDs) || budget <= tolerance
        return;
    end
    tau = clock.TimeToThreshold(:);
    velocity = max(clock.Velocity(:), 0);
    referenceScore = normalizePositive(referenceLoad, activeMask, tolerance);
    stressScore = normalizePositive(max(currentLoad ./ ...
        max(capacityState, tolerance) - riskFloor, 0), ...
        activeMask, tolerance);
    servicePressure = max(double(serviceLoads), [], 2);
    serviceScore = normalizePositive(servicePressure, activeMask, tolerance);
    velocityScore = normalizePositive(velocity, urgentMask, tolerance);
    urgencyScore = exp(-tau ./ 3.0) .* (1 + velocityScore);
    urgencyScore(~urgentMask) = 0;
    impactScore = (0.25 + urgencyScore) .* (1 + referenceScore) .* ...
        (1 + stressScore) .* (1 + serviceScore);
    impactScore(~activeMask) = 0;
    [~, seedOrder] = sortrows([-impactScore(activeIDs), ...
        double(activeIDs)], [1, 2]);
    seedID = activeIDs(seedOrder(1));
    graphDistance = graphDistanceFromSeed(adjacency, seedID, activeMask);
    localizedScore = impactScore ./ (1 + min(graphDistance, nodeCount));
    localizedScore(~activeMask) = 0;
    scoreBank = [urgencyScore, referenceScore, serviceScore, ...
        impactScore, localizedScore];
    for candidateID = 1:candidateCount
        scores = scoreBank(:, candidateID);
        if candidateID == 1
            poolIDs = urgentIDs;
        else
            poolIDs = activeIDs;
        end
        if candidateID == 5
            orderTable = table(graphDistance(poolIDs), ...
                -scores(poolIDs), double(poolIDs), ...
                'VariableNames', {'Distance','NegativeScore','Node'});
            orderTable = sortrows(orderTable, ...
                {'Distance','NegativeScore','Node'});
        else
            orderTable = table(-scores(poolIDs), ...
                tau(poolIDs), double(poolIDs), ...
                'VariableNames', {'NegativeScore','Time','Node'});
            orderTable = sortrows(orderTable, ...
                {'NegativeScore','Time','Node'});
        end
        selectedCount = min(maximumNodeCount, height(orderTable));
        selectedIDs = orderTable.Node(1:selectedCount);
        weights = max(scores(selectedIDs), tolerance);
        weights = weights ./ sum(weights);
        capacityBank(selectedIDs, candidateID) = ...
            capacityBank(selectedIDs, candidateID) + budget .* weights;
        feasible(candidateID) = all(isfinite(capacityBank(:, candidateID))) && ...
            all(capacityBank(:, candidateID) >= ...
            capacityState(:) - tolerance) && ...
            abs(sum(capacityBank(:, candidateID) - capacityState(:)) - ...
            budget) <= 100 * tolerance;
    end
end

function normalized = normalizePositive(values, mask, tolerance)
    normalized = zeros(size(values));
    values = max(double(values(:)), 0);
    scale = max(values(mask), [], 'all');
    if isempty(scale) || scale <= tolerance
        normalized(mask) = 1;
    else
        normalized(mask) = values(mask) ./ scale;
    end
end

function graphDistance = graphDistanceFromSeed(adjacency, seedNode, activeMask)
    nodeCount = size(adjacency, 1);
    graphDistance = inf(nodeCount, 1);
    graphDistance(seedNode) = 0;
    queue = zeros(nodeCount, 1);
    queueHead = 1;
    queueTail = 1;
    queue(1) = seedNode;
    while queueHead <= queueTail
        currentNode = queue(queueHead);
        queueHead = queueHead + 1;
        neighbors = find(adjacency(currentNode, :) & activeMask.');
        for neighborIndex = 1:numel(neighbors)
            nextNode = neighbors(neighborIndex);
            if ~isfinite(graphDistance(nextNode))
                graphDistance(nextNode) = graphDistance(currentNode) + 1;
                queueTail = queueTail + 1;
                queue(queueTail) = nextNode;
            end
        end
    end
end

function [overlap, explicitMismatch, rangeViolation] = ...
    scoreCurrentDemand(adjacency, candidateDemand, baseDemandMatrices, ...
    forcingIndex, intactRoutingMatrix, forwardLinearIndex, capacity, ...
    activeMask, riskFloor, horizonRounds, windowRounds, tolerance, ...
    auditExplicit)
    currentLoad = step21_cascade_utils('state_load', adjacency, ...
        candidateDemand, activeMask);
    serviceLoads = currentServiceLoads(adjacency, baseDemandMatrices, ...
        forcingIndex, candidateDemand, activeMask);
    referenceLoad = intactRoutingMatrix * ...
        candidateDemand(forwardLinearIndex);
    [overlap, ~, explicitMismatch, rangeViolation] = ...
        operatorForDemand(adjacency, candidateDemand, referenceLoad, ...
        currentLoad, serviceLoads, capacity, activeMask, riskFloor, ...
        horizonRounds, windowRounds, tolerance, auditExplicit);
end

function [trialCapacity, feasible, pulseBudget] = ...
    buildRhythmicCapacityPulse(clock, capacityState, activeMask, budget, ...
    maximumNodeCount, phase, tolerance, serviceLoads, pulseMode, damageModes)
%BUILDRHYTHMICCAPACITYPULSE Deterministic rotating capacity group.
% The three pulse modes are fixed before execution: synchronized urgency,
% all urgent nodes with service criticality, and synchronized urgency with a
% stronger service-criticality term.  Phase rotation is deterministic.
if nargin < 8 || isempty(serviceLoads)
    serviceLoads = zeros(size(capacityState, 1), 1);
end

if nargin < 9 || isempty(pulseMode)
    pulseMode = 1;
end
if nargin < 10 || isempty(damageModes)
    damageModes = zeros(size(capacityState, 1), 0);
end
urgentMask = activeMask & clock.AtRiskMask & ...
    isfinite(clock.TimeToThreshold);
urgentIDs = find(urgentMask);
if isempty(urgentIDs)
    trialCapacity = capacityState;
    feasible = false;
    pulseBudget = 0.0;
    return;
end
% Prefer the densest hazard-clock window when it is non-empty. This keeps a
% proton group coherent around a synchronized failure front instead of
% scattering the same budget across unrelated nodes.
clusterIDs = find(activeMask & clock.DensestWindowMask & ...
    isfinite(clock.TimeToThreshold));
if pulseMode == 2 || pulseMode == 4 || pulseMode == 5 || ...
        pulseMode == 6 || pulseMode == 7
    orderedPool = urgentIDs(:);
elseif numel(clusterIDs) >= 2
    orderedPool = clusterIDs(:);
else
    orderedPool = urgentIDs(:);
end
tau = clock.TimeToThreshold(orderedPool);
velocity = max(clock.Velocity(orderedPool), 0);
velocityScale = max(max(velocity), tolerance);
if isempty(serviceLoads)
    serviceScore = zeros(size(orderedPool));
elseif isvector(serviceLoads)
    serviceScore = max(double(serviceLoads(orderedPool)), 0);
else
    serviceScore = max(max(double(serviceLoads(orderedPool, :)), [], 2), 0);
end
serviceScale = max(max(serviceScore), tolerance);
urgencyScore = exp(-tau ./ 3.0) .* (1 + velocity ./ velocityScale);
serviceWeight = serviceScore ./ serviceScale;
if pulseMode == 2
    urgencyScore = urgencyScore .* (1 + serviceWeight);
elseif pulseMode == 3
    urgencyScore = urgencyScore .* (1 + 2 .* serviceWeight);
elseif pulseMode == 4
    % Diffuse-front mode keeps all urgent nodes eligible and adds a modest
    % service weight so the extra two slots cover a second hazard front.
    urgencyScore = urgencyScore .* (1 + serviceWeight);
elseif pulseMode == 5
    % Multiscale diffuse mode: retain the whole urgent front and use a
    % longer clock scale so burst and delayed fronts receive support.
    urgencyScore = exp(-tau ./ 6.0) .* ...
        (1 + 2 .* velocity ./ velocityScale) .* (1 + 2 .* serviceWeight);
elseif pulseMode == 6
    % Service-dominant multiscale mode for service-critical unknown fronts.
    urgencyScore = exp(-tau ./ 8.0) .* ...
        (1 + velocity ./ velocityScale) .* (1 + 3 .* serviceWeight);
elseif pulseMode == 7
    % Exposure-resilient mode: favor nodes which absorb the largest
    % counterfactual transfer after an at-risk node is removed.  The score
    % is derived only from the current state, not an attack-family label.
    if isempty(damageModes)
        exposureScore = zeros(size(orderedPool));
    else
        exposureScore = max(double(damageModes(orderedPool, :)), [], 2);
    end
    exposureScale = max(max(exposureScore), tolerance);
    exposureWeight = exposureScore ./ exposureScale;
    urgencyScore = exp(-tau ./ 5.0) .* ...
        (1 + 2 .* velocity ./ velocityScale) .* ...
        (1 + 3 .* serviceWeight) .* (1 + 3 .* exposureWeight);
end
sortTable = table(-urgencyScore(:), tau(:), double(orderedPool(:)), ...
    'VariableNames', {'NegativeScore','Time','Node'});
sortTable = sortrows(sortTable, {'NegativeScore','Time','Node'});
orderedIDs = sortTable.Node;
phase = mod(double(phase), numel(orderedIDs));
orderedIDs = circshift(orderedIDs, -phase);
selectedCount = min(maximumNodeCount, numel(orderedIDs));
selectedIDs = orderedIDs(1:selectedCount);
selectedTimes = clock.TimeToThreshold(selectedIDs);
selectedVelocity = max(clock.Velocity(selectedIDs), 0);
selectedVelocityScale = max(max(selectedVelocity), tolerance);
if pulseMode == 5
    weights = exp(-selectedTimes ./ 6.0) .* ...
        (1 + 2 .* selectedVelocity ./ selectedVelocityScale);
elseif pulseMode == 6
    weights = exp(-selectedTimes ./ 8.0) .* ...
        (1 + selectedVelocity ./ selectedVelocityScale);
elseif pulseMode == 7
    if isempty(damageModes)
        selectedExposure = zeros(size(selectedIDs));
    else
        selectedExposure = max(double(damageModes(selectedIDs, :)), [], 2);
    end
    selectedExposureScale = max(max(selectedExposure), tolerance);
    weights = exp(-selectedTimes ./ 5.0) .* ...
        (1 + 2 .* selectedVelocity ./ selectedVelocityScale) .* ...
        (1 + 3 .* selectedExposure ./ selectedExposureScale);
else
    weights = exp(-selectedTimes ./ 3.0) .* ...
        (1 + selectedVelocity ./ selectedVelocityScale);
end
if pulseMode == 2 || pulseMode == 3 || pulseMode == 4 || ...
        pulseMode == 5 || pulseMode == 6 || pulseMode == 7
    if isvector(serviceLoads)
        selectedService = max(double(serviceLoads(selectedIDs)), 0);
    else
        selectedService = max(max(double(serviceLoads(selectedIDs, :)), [], 2), 0);
    end
    selectedServiceScale = max(max(selectedService), tolerance);
    if pulseMode == 2 || pulseMode == 4
        weights = weights .* (1 + selectedService ./ selectedServiceScale);
    elseif pulseMode == 5
        weights = weights .* (1 + 2 .* selectedService ./ selectedServiceScale);
    elseif pulseMode == 6
        weights = weights .* (1 + 3 .* selectedService ./ selectedServiceScale);
    elseif pulseMode == 7
        weights = weights .* (1 + 2 .* selectedService ./ selectedServiceScale);
    else
        weights = weights .* (1 + 2 .* selectedService ./ selectedServiceScale);
    end
end
weights = weights ./ max(sum(weights), eps);
pulseBudget = max(0.0, double(budget));
trialCapacity = double(capacityState);
trialCapacity(selectedIDs) = trialCapacity(selectedIDs) + ...
    pulseBudget .* weights;
feasible = all(isfinite(trialCapacity)) && ...
    all(trialCapacity >= capacityState - tolerance);
end

function [trialCapacity, feasible, pulseBudget, projectionAudit] = ...
    buildCapacityPulseByMask(clock, capacityState, activeMask, budget, ...
    maximumNodeCount, phase, tolerance, serviceLoads, pulseMode, ...
    damageModes, currentLoad, riskFloor, viewMask, diagnosticFeaturePermutation)
projectionAudit = initializeProjectionAudit(viewMask);
if all(viewMask)
    [trialCapacity, feasible, pulseBudget] = ...
        buildRhythmicCapacityPulse(clock, capacityState, activeMask, budget, ...
        maximumNodeCount, phase, tolerance, serviceLoads, pulseMode, damageModes);
    projectionAudit.KFeatureReadCount = 1;
    projectionAudit.PFeatureReadCount = 1;
    projectionAudit.FFeatureReadCount = 1;
    projectionAudit.CandidateInstantiationCount = 1;
    return;
end
activeIDs = find(activeMask);
if isempty(activeIDs) || budget <= tolerance
    trialCapacity = capacityState;
    feasible = false;
    pulseBudget = 0.0;
    return;
end
nodeCount = numel(capacityState);
kScore = zeros(nodeCount, 1);
pScore = zeros(nodeCount, 1);
fScore = zeros(nodeCount, 1);
interactionScore = zeros(nodeCount, 1);
tau = inf(nodeCount, 1);
if viewMask(1)
    eligibleMask = activeMask & clock.AtRiskMask & isfinite(clock.TimeToThreshold);
    if ~any(eligibleMask)
        trialCapacity = capacityState;
        feasible = false;
        pulseBudget = 0.0;
        return;
    end
    tau = clock.TimeToThreshold(:);
    velocityScore = normalizePositive(max(clock.Velocity(:), 0), ...
        eligibleMask, tolerance);
    kScore(eligibleMask) = exp(-max(tau(eligibleMask), 0) ./ 3.0) .* ...
        (1 + velocityScore(eligibleMask));
    kScore = normalizePositive(kScore, eligibleMask, tolerance);
    orderedPool = find(eligibleMask);
    denseIDs = find(activeMask & clock.DensestWindowMask & ...
        isfinite(clock.TimeToThreshold));
    if ~(pulseMode == 2 || pulseMode == 4 || pulseMode == 5 || ...
            pulseMode == 6 || pulseMode == 7) && numel(denseIDs) >= 2
        orderedPool = denseIDs(:);
    end
    projectionAudit.KFeatureReadCount = 1;
else
    orderedPool = activeIDs(:);
end
if viewMask(2)
    pScore = normalizePositive(max(currentLoad ./ ...
        max(capacityState, tolerance) - riskFloor, 0), activeMask, tolerance);
    projectionAudit.PFeatureReadCount = 1;
end
if viewMask(3)
    if isvector(serviceLoads)
        rawService = max(double(serviceLoads(:)), 0);
    else
        rawService = max(double(serviceLoads), [], 2);
    end
    fScore = normalizePositive(rawService, activeMask, tolerance);
    projectionAudit.FFeatureReadCount = 1;
end
kScore = kScore(diagnosticFeaturePermutation);
pScore = pScore(diagnosticFeaturePermutation);
fScore = fScore(diagnosticFeaturePermutation);
interactionScore = interactionScore(diagnosticFeaturePermutation);
if viewMask(1) && viewMask(2) && ~isempty(damageModes)
    interactionScore = normalizePositive(max(double(damageModes), [], 2), ...
        activeMask, tolerance);
end
score = normalizePositive(kScore + pScore + fScore + interactionScore, ...
    activeMask, tolerance);
if ~any(viewMask) || max(score(orderedPool), [], 'all') <= tolerance
    score(orderedPool) = 1;
end
if viewMask(1)
    orderTable = table(-score(orderedPool), tau(orderedPool), ...
        double(orderedPool), 'VariableNames', {'NegativeScore','Time','Node'});
    orderTable = sortrows(orderTable, {'NegativeScore','Time','Node'});
else
    orderTable = table(-score(orderedPool), double(orderedPool), ...
        'VariableNames', {'NegativeScore','Node'});
    orderTable = sortrows(orderTable, {'NegativeScore','Node'});
end
orderedIDs = orderTable.Node;
phase = mod(double(phase), numel(orderedIDs));
orderedIDs = circshift(orderedIDs, -phase);
selectedIDs = orderedIDs(1:min(maximumNodeCount, numel(orderedIDs)));
weights = max(score(selectedIDs), tolerance);
weights = weights ./ sum(weights);
pulseBudget = max(0.0, double(budget));
trialCapacity = double(capacityState);
trialCapacity(selectedIDs) = trialCapacity(selectedIDs) + pulseBudget .* weights;
feasible = all(isfinite(trialCapacity)) && ...
    all(trialCapacity >= capacityState - tolerance);
projectionAudit.CandidateInstantiationCount = 1;
projectionAudit.NeutralCandidateInstantiationCount = double(~any(viewMask));
end

function [trialDemand, feasible] = buildStrongProtonGroupBundle(baseDemand, ...
    pairSource, pairTarget, pairComponent, exposureScore, budget, ...
    maximumDonorFraction, cyclicOffset, tolerance)
%BUILDSTRONGPROTONGROUP Two small deterministic mirror lobes form one group.
% The second lobe starts from the first lobe's demand, so the group covers
% more disjoint pairs while preserving symmetry, non-negativity and a single
% locked total budget. The caller advances cyclicOffset between decision slots.
trialDemand = double(baseDemand);
feasible = true;
lobeBudget = budget ./ 2;
for lobeIndex = 1:2
    [trialDemand, lobeFeasible] = buildMirrorBundle(trialDemand, ...
        pairSource, pairTarget, pairComponent, exposureScore, lobeBudget, ...
        maximumDonorFraction, cyclicOffset + lobeIndex - 1, tolerance);
    if ~lobeFeasible
        trialDemand = baseDemand;
        feasible = false;
        return;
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
        (1:pairCount).', 'VariableNames', {'NegativeScore', ...
        'LinearID', 'PairIndex'});
    sortTable = sortrows(sortTable, {'NegativeScore', 'LinearID'});
    order = sortTable.PairIndex;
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
        a = pairSource(firstPair);
        b = pairTarget(firstPair);
        secondPair = 0;
        for secondOrderIndex = (firstOrderIndex + 1):numel(order)
            candidatePair = order(secondOrderIndex);
            if usedDonor(candidatePair) || usedReceiver(candidatePair) || ...
                    donorCapacity(candidatePair) <= tolerance || ...
                    pairComponent(candidatePair) ~= pairComponent(firstPair)
                continue;
            end
            c = pairSource(candidatePair);
            d = pairTarget(candidatePair);
            if numel(unique([a, b, c, d])) ~= 4, continue; end
            optionOne = [pairLookup(a, c), pairLookup(b, d)];
            optionTwo = [pairLookup(a, d), pairLookup(b, c)];
            if (all(optionOne > 0) && ~any(usedDonor(optionOne))) || ...
                    (all(optionTwo > 0) && ~any(usedDonor(optionTwo)))
                secondPair = candidatePair;
                break;
            end
        end
        if secondPair == 0, continue; end
        c = pairSource(secondPair);
        d = pairTarget(secondPair);
        delta = min([donorCapacity(firstPair), ...
            donorCapacity(secondPair), remaining ./ 2]);
        if delta <= tolerance, continue; end
        optionOne = [pairLookup(a, c), pairLookup(b, d)];
        optionTwo = [pairLookup(a, d), pairLookup(b, c)];
        optionOneScore = inf;
        optionTwoScore = inf;
        if all(optionOne > 0) && ~any(usedDonor(optionOne))
            optionOneScore = sum(exposureScore(optionOne));
        end
        if all(optionTwo > 0) && ~any(usedDonor(optionTwo))
            optionTwoScore = sum(exposureScore(optionTwo));
        end
        if optionOneScore < optionTwoScore - tolerance || ...
                (isfinite(optionOneScore) && ...
                abs(optionOneScore - optionTwoScore) <= tolerance && ...
                sum(linearID(optionOne)) <= sum(linearID(optionTwo)))
            receiverPairs = optionOne;
        else
            receiverPairs = optionTwo;
        end
        assert(any(isfinite([optionOneScore, optionTwoScore])), ...
            'No non-cancelling mirror receiver remained.');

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
    feasible = remaining <= tolerance && ...
        min(trialDemand, [], 'all') >= -tolerance;
    if ~feasible, trialDemand = baseDemand; end
end

function demand = changeSymmetricPair(demand, sourceNode, targetNode, amount)
    demand(sourceNode, targetNode) = ...
        demand(sourceNode, targetNode) + amount;
    demand(targetNode, sourceNode) = ...
        demand(targetNode, sourceNode) + amount;
end

function [overlap, damageModes, explicitMismatch, rangeViolation] = ...
    operatorForDemand(adjacency, demandMatrix, referenceLoad, currentLoad, ...
    serviceLoadMatrix, capacity, activeMask, riskFloor, horizonRounds, ...
    windowRounds, tolerance, auditExplicit)
    clock = step21_cascade_utils('clock_state', referenceLoad, ...
        currentLoad, capacity, activeMask, riskFloor, horizonRounds, ...
        windowRounds, tolerance);
    dangerNodeID = find(clock.AtRiskMask);
    damageModes = zeros(numel(capacity), numel(dangerNodeID));
    for dangerIndex = 1:numel(dangerNodeID)
        counterfactualActiveMask = activeMask;
        counterfactualActiveMask(dangerNodeID(dangerIndex)) = false;
        counterfactualLoad = step21_cascade_utils('state_load', ...
            adjacency, demandMatrix, counterfactualActiveMask);
        transfer = max(counterfactualLoad - currentLoad, 0);
        transfer(~counterfactualActiveMask) = 0;
        damageModes(:, dangerIndex) = transfer ./ max(capacity, eps);
    end
    if ~isempty(dangerNodeID)
        weights = exp(-clock.TimeToThreshold(dangerNodeID) ./ ...
            horizonRounds);
        damageModes = damageModes .* sqrt(weights(:).');
    end
    serviceModes = serviceLoadMatrix ./ max(capacity, eps);
    serviceModes(~activeMask, :) = 0;
    damageModes(~activeMask, :) = 0;
    overlap = gramOperatorOverlap(serviceModes, damageModes, tolerance);
    rangeViolation = double(overlap < -1.0e-8 || overlap > 1 + 1.0e-8);
    if auditExplicit
        explicitValue = explicitOperatorOverlap( ...
            serviceModes, damageModes, tolerance);
        explicitMismatch = abs(overlap - explicitValue);
    else
        explicitMismatch = 0;
    end
end

function [routeCatalog, pairSource, pairTarget, pairComponent, ...
    componentLabels] = activeRoutingCatalog(adjacency, activeMask)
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

function [audit, shiftedBudget] = auditMirrorDemand( ...
    baseDemand, trialDemand, componentLabels, tolerance)
    nodeCount = size(baseDemand, 1);
    upperMask = triu(true(nodeCount, nodeCount), 1);
    difference = trialDemand - baseDemand;
    removed = max(-difference(upperMask), 0);
    added = max(difference(upperMask), 0);
    shiftedBudget = sum(removed);
    audit = struct();
    audit.SymmetryMismatch = max(abs(trialDemand - trialDemand.'), [], 'all');
    audit.DiagonalMismatch = max(abs(diag(trialDemand)));
    audit.MinimumEntry = min(trialDemand, [], 'all');
    audit.TotalODMismatch = abs(sum(trialDemand(upperMask)) - ...
        sum(baseDemand(upperMask)));
    audit.NodeMarginMismatch = max(abs(sum(trialDemand, 2) - ...
        sum(baseDemand, 2)));
    audit.AdditionRemovalMismatch = abs(sum(added) - sum(removed));
    audit.ComponentODMismatch = 0;
    for componentIndex = 1:max(componentLabels)
        nodes = find(componentLabels == componentIndex);
        if numel(nodes) < 2, continue; end
        componentUpper = triu(true(numel(nodes), numel(nodes)), 1);
        baseBlock = baseDemand(nodes, nodes);
        trialBlock = trialDemand(nodes, nodes);
        audit.ComponentODMismatch = max(audit.ComponentODMismatch, ...
            abs(sum(trialBlock(componentUpper)) - ...
            sum(baseBlock(componentUpper))));
    end
    assert(audit.MinimumEntry >= -10 .* tolerance, ...
        'A mirror demand became materially negative.');
end

function audit = emptyRollingAudit()
    audit = struct();
    audit.MaximumSymmetryMismatch = 0;
    audit.MaximumDiagonalMismatch = 0;
    audit.MinimumDemandEntry = inf;
    audit.MaximumTotalODMismatch = 0;
    audit.MaximumNodeMarginMismatch = 0;
    audit.MaximumComponentODMismatch = 0;
    audit.MaximumRoundBudgetMismatch = 0;
    audit.MaximumCumulativeBudgetExcess = 0;
    audit.MaximumAdditionRemovalMismatch = 0;
    audit.MaximumExplicitOperatorMismatch = 0;
    audit.OperatorRangeViolationCount = 0;
    audit.OmegaActionViolationCount = 0;
    audit.CandidateReproducibilityMismatchCount = 0;
    audit.GraphRiskReproducibilityMismatchCount = 0;
    audit.UnsafeThreeGraphActionCount = 0;
    audit.RejectedUnsafeThreeGraphTrialCount = 0;
    audit.ServiceCertificateViolationCount = 0;
    audit.ServiceCertificateReproducibilityMismatchCount = 0;
    audit.MaximumServiceCertificateExcess = 0;
    audit.ServiceCertificateEvaluationCount = 0;
    audit.PreTriggerServiceCertificateViolationCount = 0;
    audit.MaximumGraphAdjacencySymmetryMismatch = 0;
    audit.MaximumGraphAdjacencyDiagonalMismatch = 0;
    audit.MinimumGraphAdjacencyEntry = inf;
    audit.MaximumGraphLaplacianSymmetryMismatch = 0;
    audit.MaximumGraphLaplacianRowSumMismatch = 0;
    audit.MinimumGraphLaplacianEigenvalue = 0;
    audit.MinimumGraphMappingEntry = inf;
    audit.GraphMappingDimensionViolationCount = 0;
    audit.TopologyCoherenceEvaluationCount = 0;
    audit.RandomLikeEvaluationCount = 0;
    audit.TopologyCoherenceReproducibilityMismatchCount = 0;
    audit.FilteredSpatialViewOneCandidateCount = 0;
    audit.SpatialViewOneSelectionViolationCount = 0;
    audit.RandomLikePreinitialAbstentionCount = 0;
end

function summary = summarizeAttackSlice(sliceRows, ...
    scenarioRealizationPosition, scenarioTopologyIndex, topologyLabels, ...
    selectedRealizationPositions, finalFailedFraction, finalServiceLoss, ...
    actionCount, usedBudget, policyLabels, capacityPolicyIndex, tolerance)
    policyCount = numel(policyLabels);
    topologyCount = numel(topologyLabels);
    realizationCount = numel(selectedRealizationPositions);
    sliceFailure = mean(finalFailedFraction(sliceRows, :), 1);
    sliceService = mean(finalServiceLoss(sliceRows, :), 1);
    sliceActions = sum(actionCount(sliceRows, :), 1);
    sliceBudget = sum(usedBudget(sliceRows, :), 1);
    failureReduction = (sliceFailure(2) - sliceFailure) ./ ...
        max(sliceFailure(2), eps);
    serviceReduction = (sliceService(2) - sliceService) ./ ...
        max(sliceService(2), eps);
    summary.PolicyTable = table(string(policyLabels(:)), ...
        sliceFailure(:), sliceService(:), failureReduction(:), ...
        serviceReduction(:), sliceActions(:), sliceBudget(:), ...
        'VariableNames', {'Policy','Failure','ServiceLoss', ...
        'FailureReduction','ServiceReduction','Actions','UsedBudget'});

    topologyFailure = zeros(topologyCount, policyCount);
    topologyService = zeros(topologyCount, policyCount);
    for topologyIndex = 1:topologyCount
        rows = sliceRows & scenarioTopologyIndex == topologyIndex;
        topologyFailure(topologyIndex, :) = ...
            mean(finalFailedFraction(rows, :), 1);
        topologyService(topologyIndex, :) = ...
            mean(finalServiceLoss(rows, :), 1);
    end
    summary.TopologyNonWorseCount = sum( ...
        topologyFailure <= topologyFailure(:, 2) + tolerance & ...
        topologyService <= topologyService(:, 2) + tolerance, 1);
    summary.TopologyStrictCount = sum( ...
        topologyFailure(:, capacityPolicyIndex) < ...
        topologyFailure(:, 2) - tolerance & ...
        topologyService(:, capacityPolicyIndex) < ...
        topologyService(:, 2) - tolerance);

    stratumCount = realizationCount * topologyCount;
    realizationPosition = zeros(stratumCount, 1);
    topology = strings(stratumCount, 1);
    uniformFailure = zeros(stratumCount, 1);
    uniformService = zeros(stratumCount, 1);
    capacityFailure = zeros(stratumCount, 1);
    capacityService = zeros(stratumCount, 1);
    capacityActions = zeros(stratumCount, 1);
    rowIndex = 0;
    for realizationIndex = 1:realizationCount
        currentRealization = selectedRealizationPositions(realizationIndex);
        for topologyIndex = 1:topologyCount
            rowIndex = rowIndex + 1;
            rows = sliceRows & ...
                scenarioRealizationPosition == currentRealization & ...
                scenarioTopologyIndex == topologyIndex;
            realizationPosition(rowIndex) = currentRealization;
            topology(rowIndex) = string(topologyLabels{topologyIndex});
            uniformFailure(rowIndex) = mean(finalFailedFraction(rows, 2));
            uniformService(rowIndex) = mean(finalServiceLoss(rows, 2));
            capacityFailure(rowIndex) = ...
                mean(finalFailedFraction(rows, capacityPolicyIndex));
            capacityService(rowIndex) = ...
                mean(finalServiceLoss(rows, capacityPolicyIndex));
            capacityActions(rowIndex) = ...
                sum(actionCount(rows, capacityPolicyIndex));
        end
    end
    nonWorse = capacityFailure <= uniformFailure + tolerance & ...
        capacityService <= uniformService + tolerance;
    summary.StratumTable = table(realizationPosition, topology, ...
        uniformFailure, uniformService, capacityFailure, capacityService, ...
        capacityActions, nonWorse, ...
        'VariableNames', {'RealizationPosition','Topology', ...
        'UniformFailure','UniformServiceLoss','CapacityGroupFailure', ...
        'CapacityGroupServiceLoss','CapacityGroupActions', ...
        'CapacityNonWorse'});
    summary.StratumNonWorseCount = sum(nonWorse);
    summary.StratumCount = stratumCount;
    summary.FailureReductionByPolicy = failureReduction;
    summary.ServiceReductionByPolicy = serviceReduction;
    summary.FailureReduction = failureReduction(capacityPolicyIndex);
    summary.ServiceReduction = serviceReduction(capacityPolicyIndex);
    summary.SixPercentPass = ...
        summary.FailureReduction >= 0.06 && ...
        summary.ServiceReduction >= 0.06;
end

function audit = mergeRollingAudit(audit, addition)
    minimumFields = {'MinimumDemandEntry', ...
        'MinimumGraphAdjacencyEntry', 'MinimumGraphLaplacianEigenvalue', ...
        'MinimumGraphMappingEntry'};
    countFields = {'OperatorRangeViolationCount', ...
        'OmegaActionViolationCount', 'CandidateReproducibilityMismatchCount', ...
        'GraphRiskReproducibilityMismatchCount', ...
        'UnsafeThreeGraphActionCount', ...
        'RejectedUnsafeThreeGraphTrialCount', ...
        'ServiceCertificateViolationCount', ...
        'ServiceCertificateReproducibilityMismatchCount', ...
        'ServiceCertificateEvaluationCount', ...
        'PreTriggerServiceCertificateViolationCount', ...
        'GraphMappingDimensionViolationCount', ...
        'TopologyCoherenceEvaluationCount', 'RandomLikeEvaluationCount', ...
        'TopologyCoherenceReproducibilityMismatchCount', ...
        'FilteredSpatialViewOneCandidateCount', ...
        'SpatialViewOneSelectionViolationCount', ...
        'RandomLikePreinitialAbstentionCount'};
    fields = fieldnames(audit);
    for fieldIndex = 1:numel(fields)
        fieldName = fields{fieldIndex};
        if ismember(fieldName, minimumFields)
            audit.(fieldName) = min(audit.(fieldName), addition.(fieldName));
        elseif ismember(fieldName, countFields)
            audit.(fieldName) = audit.(fieldName) + addition.(fieldName);
        else
            audit.(fieldName) = max(audit.(fieldName), addition.(fieldName));
        end
    end
end

function audit = mergeMoveAudit(audit, moveAudit)
    audit.MaximumSymmetryMismatch = max(audit.MaximumSymmetryMismatch, ...
        moveAudit.SymmetryMismatch);
    audit.MaximumDiagonalMismatch = max(audit.MaximumDiagonalMismatch, ...
        moveAudit.DiagonalMismatch);
    audit.MinimumDemandEntry = min(audit.MinimumDemandEntry, ...
        moveAudit.MinimumEntry);
    audit.MaximumTotalODMismatch = max(audit.MaximumTotalODMismatch, ...
        moveAudit.TotalODMismatch);
    audit.MaximumNodeMarginMismatch = max(audit.MaximumNodeMarginMismatch, ...
        moveAudit.NodeMarginMismatch);
    audit.MaximumComponentODMismatch = max( ...
        audit.MaximumComponentODMismatch, moveAudit.ComponentODMismatch);
    audit.MaximumAdditionRemovalMismatch = max( ...
        audit.MaximumAdditionRemovalMismatch, ...
        moveAudit.AdditionRemovalMismatch);
end

function selectedID = lockedLexicographicCandidate(candidateIDs, ...
    primaryScore, secondaryScore, tertiaryScore, tolerance)
    candidateIDs = sort(double(candidateIDs(:)));
    if isempty(candidateIDs)
        selectedID = NaN;
        return;
    end
    selectedID = candidateIDs(1);
    for currentID = candidateIDs(2:end).'
        if primaryScore(currentID) < ...
                primaryScore(selectedID) - tolerance
            selectedID = currentID;
        elseif abs(primaryScore(currentID) - ...
                primaryScore(selectedID)) <= tolerance
            if secondaryScore(currentID) < ...
                    secondaryScore(selectedID) - tolerance
                selectedID = currentID;
            elseif abs(secondaryScore(currentID) - ...
                    secondaryScore(selectedID)) <= tolerance
                if tertiaryScore(currentID) < ...
                        tertiaryScore(selectedID) - tolerance || ...
                        (abs(tertiaryScore(currentID) - ...
                        tertiaryScore(selectedID)) <= tolerance && ...
                        currentID < selectedID)
                    selectedID = currentID;
                end
            end
        end
    end
end

function overlap = gramOperatorOverlap(serviceModes, damageModes, tolerance)
    serviceGram = serviceModes.' * serviceModes;
    damageGram = damageModes.' * damageModes;
    serviceEnergy = norm(serviceGram, 'fro');
    damageEnergy = norm(damageGram, 'fro');
    if serviceEnergy <= tolerance || damageEnergy <= tolerance
        overlap = 0;
        return;
    end
    numerator = norm(serviceModes.' * damageModes, 'fro') .^ 2;
    overlap = numerator ./ (serviceEnergy .* damageEnergy);
    overlap = double(overlap(1));
    assert(overlap >= -1.0e-8 && overlap <= 1 + 1.0e-8, ...
        'An operator overlap left its mathematical range.');
    overlap = min(max(overlap, 0), 1);
end

function overlap = explicitOperatorOverlap( ...
    serviceModes, damageModes, tolerance)
    serviceOperator = serviceModes * serviceModes.';
    damageOperator = damageModes * damageModes.';
    serviceEnergy = norm(serviceOperator, 'fro');
    damageEnergy = norm(damageOperator, 'fro');
    if serviceEnergy <= tolerance || damageEnergy <= tolerance
        overlap = 0;
        return;
    end
    overlap = sum(serviceOperator .* damageOperator, 'all') ./ ...
        (serviceEnergy .* damageEnergy);
    overlap = min(max(overlap, 0), 1);
end

function value = maximumAbsolute(matrix)
    if isempty(matrix)
        value = 0;
    else
        value = max(abs(matrix), [], 'all');
    end
end

function audit = initializeProjectionAudit(viewMask)
audit = struct();
audit.ViewMask = logical(viewMask(:).');
audit.KFeatureReadCount = 0;
audit.PFeatureReadCount = 0;
audit.FFeatureReadCount = 0;
audit.CandidateInstantiationCount = 0;
audit.NeutralCandidateInstantiationCount = 0;
audit.DisabledViewReadCount = 0;
audit.TerminalSimulatorID = 'deterministicCascadeCertificate';
audit.TerminalCertificateEvaluationCount = 0;
end

function total = mergeProjectionAudit(total, addition)
total.KFeatureReadCount = total.KFeatureReadCount + ...
    addition.KFeatureReadCount;
total.PFeatureReadCount = total.PFeatureReadCount + ...
    addition.PFeatureReadCount;
total.FFeatureReadCount = total.FFeatureReadCount + ...
    addition.FFeatureReadCount;
total.CandidateInstantiationCount = total.CandidateInstantiationCount + ...
    addition.CandidateInstantiationCount;
total.NeutralCandidateInstantiationCount = ...
    total.NeutralCandidateInstantiationCount + ...
    addition.NeutralCandidateInstantiationCount;
readCounts = [total.KFeatureReadCount, total.PFeatureReadCount, ...
    total.FFeatureReadCount];
total.DisabledViewReadCount = sum(readCounts(~total.ViewMask));
end

function digest = fileSHA256(filePath)
    assert(~contains(filePath, '"'), ...
        'A quoted path cannot be hashed by the locked Windows command.');
    [status, commandOutput] = system(sprintf( ...
        'certutil -hashfile "%s" SHA256', filePath));
    assert(status == 0, 'SHA-256 generation failed for %s.', filePath);
    hashTokens = regexp(commandOutput, ...
        '(?i)(?<![0-9a-f])[0-9a-f]{64}(?![0-9a-f])', 'match');
    assert(isscalar(hashTokens), ...
        'SHA-256 output was not uniquely parseable for %s.', filePath);
    digest = lower(hashTokens{1});
end



function run_sequential_measured_od_k7(networkIndex, runMode)
% Multi-window measured-OD replay with inherited damage and capacity.

if nargin < 1 || isempty(networkIndex), networkIndex = 1; end
if nargin < 2 || isempty(runMode), runMode = 'smoke'; end
networkIndex = double(networkIndex);
runMode = lower(char(string(runMode)));
assert(ismember(networkIndex,[1 2]));
assert(ismember(runMode,{'smoke','formal'}));

scriptDirectory = fileparts(mfilename('fullpath'));
packageRoot = fileparts(fileparts(scriptDirectory));
inputDirectory = fullfile(packageRoot,'data','inputs');
controllerDirectory = fullfile(packageRoot,'code','controller');
rawDataDirectory = fullfile(packageRoot,'data','raw');
addpath(scriptDirectory,'-begin');
addpath(controllerDirectory,'-end');

expected = struct();
expected.SequenceCore = ...
    '05A88F791472B775513F768A82374AF952FB198774F7A71B23B2EC222C6A4254';
expected.Protocol = ...
    '5F519D9C27168A14EC51FECC2BB5CFB181F67DA5BB9A07F85E82B863F5FF9F15';
expected.Utility = ...
    '7E49F091CA660C77A765E2BAA27052955DEEB8A40B593CEC71DC07D0BC8280C9';
expected.Step14 = ...
    'C1236E0E0D39AF6B4D0C1454253B019C9BAFD6824F60EB799BBF81C30B56BA99';
expected.Step18 = ...
    'F1ED961BBAE201E36C8577656DC08C9278486B746ABA07B34C20412255A1B2AA';
expected.Step19 = ...
    'AEBBCE955273A27A80173C289B7F653C438906013BC1C11B9A2A7FB8315CF56F';
protocolFile = fullfile(scriptDirectory,'SEQUENTIAL_PROTOCOL.md');
coreFile = fullfile(scriptDirectory,'henon_step24at_sequence_core.m');
step14File = fullfile(inputDirectory,'Step14_OD_demand_injection_and_routing_response.mat');
step18File = fullfile(inputDirectory,'Step18_five_signal_source_ablation_cascade.mat');
step19File = fullfile(inputDirectory,'Step19_multinode_trigger_postforcing_causal_test.mat');
assert(strcmp(localSHA256(coreFile),expected.SequenceCore));
assert(strcmp(localSHA256(protocolFile),expected.Protocol));
assert(strcmp(localSHA256(fullfile(controllerDirectory,'step21_cascade_utils.m')),expected.Utility));
assert(strcmp(localSHA256(step14File),expected.Step14));
assert(strcmp(localSHA256(step18File),expected.Step18));
assert(strcmp(localSHA256(step19File),expected.Step19));

if networkIndex == 1
    networkLabel = 'Abilene'; bundleIndex = 1; sampleMinutes = 5;
    bundleFile = fullfile(inputDirectory,'Step24BB_sndlib_communication_bundle.mat');
    archiveFolder = fullfile(rawDataDirectory,'abilene', ...
        'directed-abilene-zhang-5min-over-6months-ALL-native');
    filePattern = 'demandMatrix-abilene-zhang-5min-*.txt';
    sourceArchive = fullfile(rawDataDirectory,'abilene', ...
        'directed-abilene-zhang-5min-over-6months-ALL-native.tgz');
else
    networkLabel = 'GEANT'; bundleIndex = 2; sampleMinutes = 15;
    bundleFile = fullfile(inputDirectory,'Step24BG_topohub_sndlib_boundary_bundle.mat');
    archiveFolder = fullfile(rawDataDirectory,'geant', ...
        'directed-geant-uhlig-15min-over-4months-ALL-native');
    filePattern = 'demandMatrix-geant-uhlig-15min-*.txt';
    sourceArchive = fullfile(rawDataDirectory,'geant','geant_dynamic.tgz');
end
assert(isfile(bundleFile) && isfolder(archiveFolder) && isfile(sourceArchive));

bundle = load(bundleFile,'topologyLabels','networkAdjacency', ...
    'targetClusterAssignments','nodeIDs');
bundleLabels = cellstr(string(bundle.topologyLabels(:)));
assert(strcmpi(bundleLabels{bundleIndex},networkLabel));
adjacency = logical(bundle.networkAdjacency{bundleIndex});
nodeID = cellstr(string(bundle.nodeIDs{bundleIndex}(:)));
targetGroupID = double(bundle.targetClusterAssignments{bundleIndex}(:));
nodeCount = size(adjacency,1);
physicalDistances = distances(graph(double(adjacency)));
assert(all(isfinite(physicalDistances),'all'));
[routingMatrix,pairSource,pairTarget] = step21_cascade_utils('build_routing',adjacency);
pairCount = numel(pairSource);
forwardLinearIndex = sub2ind([nodeCount nodeCount],pairSource,pairTarget);
reverseLinearIndex = sub2ind([nodeCount nodeCount],pairTarget,pairSource);
[bundleLookup,bundleCount] = localBuildBundleLookup(targetGroupID);

source = load(step14File,'rankMatchedSourceTemplates','sourceClusterID');
step18 = load(step18File,'analysisConfiguration');
step19 = load(step19File,'snapshotIndices','snapshotClusterPermutation');
assert(double(step18.analysisConfiguration.HighResponseMappingIndex)==1);
sourceSignalTemplates = cat(3,double(source.rankMatchedSourceTemplates(:,:,3)), ...
    double(source.rankMatchedSourceTemplates(:,:,4)));
sourceClusterID = double(source.sourceClusterID(:));
sourceClusterLabels = unique(sourceClusterID,'sorted');
targetSignals = mapSignalsVariableSize(adjacency,sourceSignalTemplates, ...
    sourceClusterID,sourceClusterLabels,targetGroupID,double(step19.snapshotIndices(:).'), ...
    double(step19.snapshotClusterPermutation));
evaluationSnapshotPosition = 66;
screeningSnapshotPositions = [6 42 72];

files = dir(fullfile(archiveFolder,filePattern));
[fileTimes,filePaths] = indexNativeFiles(files,archiveFolder);
validTimestampMask = true(size(fileTimes));
if networkIndex == 2
    validTimestampMask = ~knownInvalidGeantTimestamp(fileTimes);
end
sequenceMinutes = sampleMinutes:sampleMinutes:60;
[anchorTimes,anchorIndices] = selectAnchors(fileTimes,sequenceMinutes, ...
    runMode,validTimestampMask);
anchorCount = numel(anchorTimes);
windowCount = numel(sequenceMinutes);

defenseCapacityMargin = 0.25;
disturbanceStrength = 0.20;
maximumDonorPairFraction = 1.00;
maximumDecisionSlots = 3;
capacityGroupBudgetFraction = 0.50;
capacityGroupNodeCount = 12;
capacityGroupPhaseStride = 1;
preinitialBudgetFractions = [0.25 0.50 0.75 1.00];
legacyCandidateCount = 6;
numericalTolerance = 1.0e-10;
strictRiskTolerance = 1.0e-12;
psdTolerance = 1.0e-8;
riskFloor = 0.80;
forecastHorizonRounds = 5.0;
synchronyWindowRounds = 1.0;
matchedRandomCandidateSequence = [4 1 6];
adaptiveState = struct('ViewWeights',[1/3 1/3 1/3], ...
    'CandidateBias',zeros(legacyCandidateCount,1), ...
    'WarningHorizonRounds',forecastHorizonRounds,'ActionFraction',1.0);
triggerLabels = {'Independent chaos';'Cluster-Laplacian chaos'};
functionalCurrentOnly = true;
candidateCurrentOnly = true;
preinitialOnly = false;

scenarioCount = anchorCount*numel(triggerLabels);
Network = repmat(string(networkLabel),scenarioCount,1);
AnchorTime = NaT(scenarioCount,1);
EndTime = NaT(scenarioCount,1);
SampleMinutes = repmat(sampleMinutes,scenarioCount,1);
WindowCount = repmat(windowCount,scenarioCount,1);
Trigger = strings(scenarioCount,1);
InitialFailureCount = zeros(scenarioCount,1);
UniformFailure = zeros(scenarioCount,1);
UniformServiceLoss = zeros(scenarioCount,1);
SingleKPFFailure = zeros(scenarioCount,1);
SingleKPFServiceLoss = zeros(scenarioCount,1);
EnsembleK7Failure = zeros(scenarioCount,1);
EnsembleK7ServiceLoss = zeros(scenarioCount,1);
UniformFailureAUC = zeros(scenarioCount,1);
UniformServiceAUC = zeros(scenarioCount,1);
SingleFailureAUC = zeros(scenarioCount,1);
SingleServiceAUC = zeros(scenarioCount,1);
EnsembleFailureAUC = zeros(scenarioCount,1);
EnsembleServiceAUC = zeros(scenarioCount,1);
SingleActions = zeros(scenarioCount,1);
SingleUsedBudget = zeros(scenarioCount,1);
SingleAbstentions = zeros(scenarioCount,1);
SingleRuntimeSeconds = zeros(scenarioCount,1);
EnsembleActions = zeros(scenarioCount,1);
EnsembleUsedBudget = zeros(scenarioCount,1);
EnsembleAbstentions = zeros(scenarioCount,1);
EnsembleRuntimeSeconds = zeros(scenarioCount,1);
MaximumInputTotalODMismatch = zeros(scenarioCount,1);
trajectoryRowCount = scenarioCount*windowCount*3;
TrajectoryScenario = zeros(trajectoryRowCount,1);
TrajectoryArm = strings(trajectoryRowCount,1);
TrajectoryTime = NaT(trajectoryRowCount,1);
TrajectoryFailure = zeros(trajectoryRowCount,1);
TrajectoryServiceLoss = zeros(trajectoryRowCount,1);
singleAuditTotal = initializeAuditTotal();
ensembleAuditTotal = initializeAuditTotal();
scenarioRow = 0;
trajectoryRow = 0;

fprintf('\nSEQUENTIAL MEASURED OD K7 | %s | %s | anchors=%d windows=%d\n', ...
    networkLabel,runMode,anchorCount,windowCount);
for anchorIndex = 1:anchorCount
    neutralDirected = parseNativeDemand(filePaths{anchorIndices(anchorIndex)},nodeID);
    neutralPairsRaw = unorderedPairs(neutralDirected,pairSource,pairTarget);
    targetTotal = double(pairCount);
    neutralPairs = neutralPairsRaw.*targetTotal./sum(neutralPairsRaw);
    neutralDemand = pairVectorToMatrix(neutralPairs,forwardLinearIndex, ...
        reverseLinearIndex,nodeCount);
    baselineLoad = routingMatrix*neutralPairs;
    positiveBaselineLoad = baselineLoad(baselineLoad>numericalTolerance);
    defenseCapacity = (1+defenseCapacityMargin).*baselineLoad;
    networkMedianLoad = median(positiveBaselineLoad);

    triggerDemand = zeros(nodeCount,nodeCount,2);
    triggerPairs = zeros(pairCount,2);
    for triggerIndex = 1:2
        nodeSignal = targetSignals(:,evaluationSnapshotPosition,triggerIndex);
        [triggerPairs(:,triggerIndex),triggerDemand(:,:,triggerIndex)] = ...
            perturbRealDemand(neutralPairs,nodeSignal,disturbanceStrength, ...
            pairSource,pairTarget,forwardLinearIndex,reverseLinearIndex,nodeCount);
    end
    screeningDemandMatrices = zeros(nodeCount,nodeCount,7);
    screeningDemandMatrices(:,:,1) = neutralDemand;
    for positionIndex = 1:numel(screeningSnapshotPositions)
        for familyIndex = 1:2
            nodeSignal = targetSignals(:,screeningSnapshotPositions(positionIndex),familyIndex);
            [~,screenDemand] = perturbRealDemand(neutralPairs,nodeSignal, ...
                disturbanceStrength,pairSource,pairTarget,forwardLinearIndex, ...
                reverseLinearIndex,nodeCount);
            screeningDemandMatrices(:,:,1+2*(positionIndex-1)+familyIndex) = screenDemand;
        end
    end

    sequenceDemands = zeros(nodeCount,nodeCount,windowCount);
    sequenceTotalMismatch = zeros(windowCount,1);
    for windowIndex = 1:windowCount
        timestamp = anchorTimes(anchorIndex)+minutes(sequenceMinutes(windowIndex));
        fileIndex = find(fileTimes==timestamp,1,'first');
        assert(~isempty(fileIndex) && validTimestampMask(fileIndex));
        directed = parseNativeDemand(filePaths{fileIndex},nodeID);
        rawPairs = unorderedPairs(directed,pairSource,pairTarget);
        pairs = rawPairs.*targetTotal./sum(rawPairs);
        sequenceDemands(:,:,windowIndex) = pairVectorToMatrix(pairs, ...
            forwardLinearIndex,reverseLinearIndex,nodeCount);
        sequenceTotalMismatch(windowIndex) = abs(sum(pairs)-targetTotal);
    end

    for triggerIndex = 1:2
        scenarioRow = scenarioRow+1;
        initialDefenseMask = routingMatrix*triggerPairs(:,triggerIndex) > ...
            defenseCapacity+numericalTolerance.*max(defenseCapacity,1);
        [uniformFailureTrajectory,uniformServiceTrajectory] = ...
            deterministicMeasuredSequence(adjacency,sequenceDemands, ...
            defenseCapacity,initialDefenseMask,targetTotal,numericalTolerance);
        firstContinuation = sequenceDemands(:,:,1);
        commonArguments = {adjacency,physicalDistances,reshape(firstContinuation, ...
            nodeCount,nodeCount,1),1,routingMatrix,forwardLinearIndex,targetTotal, ...
            maximumDecisionSlots,maximumDonorPairFraction,legacyCandidateCount, ...
            riskFloor,forecastHorizonRounds,synchronyWindowRounds,targetGroupID, ...
            bundleLookup,bundleCount,matchedRandomCandidateSequence,numericalTolerance, ...
            strictRiskTolerance,psdTolerance,adaptiveState,false, ...
            min(capacityGroupNodeCount,nodeCount),capacityGroupPhaseStride, ...
            zeros(nodeCount,0),triggerDemand(:,:,triggerIndex),neutralDemand, ...
            preinitialBudgetFractions};

        timerValue = tic;
        [singleResult,singleAudit] = henon_step24at_sequence_core(18, ...
            commonArguments{1:6},defenseCapacity,initialDefenseMask, ...
            commonArguments{7},capacityGroupBudgetFraction*networkMedianLoad, ...
            commonArguments{8:end},logical([1 1 1]),functionalCurrentOnly, ...
            candidateCurrentOnly,zeros(nodeCount,nodeCount,0),preinitialOnly);
        [singleFailureTrajectory,singleServiceTrajectory] = ...
            resumeMeasuredSequence(adjacency,sequenceDemands,singleResult, ...
            targetTotal,numericalTolerance);
        SingleRuntimeSeconds(scenarioRow) = toc(timerValue);

        timerValue = tic;
        [ensembleResult,ensembleAudit] = henon_step24at_sequence_core(18, ...
            commonArguments{1:6},defenseCapacity,initialDefenseMask, ...
            commonArguments{7},capacityGroupBudgetFraction*networkMedianLoad, ...
            commonArguments{8:end},logical([1 1 1]),functionalCurrentOnly, ...
            candidateCurrentOnly,screeningDemandMatrices,preinitialOnly);
        [ensembleFailureTrajectory,ensembleServiceTrajectory] = ...
            resumeMeasuredSequence(adjacency,sequenceDemands,ensembleResult, ...
            targetTotal,numericalTolerance);
        EnsembleRuntimeSeconds(scenarioRow) = toc(timerValue);
        assert(localAuditPass(singleAudit,numericalTolerance));
        assert(localAuditPass(ensembleAudit,numericalTolerance));
        assert(singleAudit.EnsembleScreenFieldCount==0);
        assert(ensembleAudit.EnsembleScreenFieldCount==7);
        singleAuditTotal = updateAuditTotal(singleAuditTotal,singleAudit);
        ensembleAuditTotal = updateAuditTotal(ensembleAuditTotal,ensembleAudit);

        AnchorTime(scenarioRow)=anchorTimes(anchorIndex);
        EndTime(scenarioRow)=anchorTimes(anchorIndex)+minutes(60);
        Trigger(scenarioRow)=string(triggerLabels{triggerIndex});
        InitialFailureCount(scenarioRow)=sum(initialDefenseMask);
        UniformFailure(scenarioRow)=uniformFailureTrajectory(end);
        UniformServiceLoss(scenarioRow)=uniformServiceTrajectory(end);
        SingleKPFFailure(scenarioRow)=singleFailureTrajectory(end);
        SingleKPFServiceLoss(scenarioRow)=singleServiceTrajectory(end);
        EnsembleK7Failure(scenarioRow)=ensembleFailureTrajectory(end);
        EnsembleK7ServiceLoss(scenarioRow)=ensembleServiceTrajectory(end);
        UniformFailureAUC(scenarioRow)=mean(uniformFailureTrajectory);
        UniformServiceAUC(scenarioRow)=mean(uniformServiceTrajectory);
        SingleFailureAUC(scenarioRow)=mean(singleFailureTrajectory);
        SingleServiceAUC(scenarioRow)=mean(singleServiceTrajectory);
        EnsembleFailureAUC(scenarioRow)=mean(ensembleFailureTrajectory);
        EnsembleServiceAUC(scenarioRow)=mean(ensembleServiceTrajectory);
        SingleActions(scenarioRow)=singleResult.ActionCount;
        SingleUsedBudget(scenarioRow)=singleResult.UsedBudget;
        SingleAbstentions(scenarioRow)=singleResult.AbstentionCount;
        EnsembleActions(scenarioRow)=ensembleResult.ActionCount;
        EnsembleUsedBudget(scenarioRow)=ensembleResult.UsedBudget;
        EnsembleAbstentions(scenarioRow)=ensembleResult.AbstentionCount;
        MaximumInputTotalODMismatch(scenarioRow)=max([sequenceTotalMismatch; ...
            abs(sum(neutralPairs)-targetTotal); ...
            abs(sum(triggerPairs(:,triggerIndex))-targetTotal)]);

        armNames = ["Uniform","Standard KPF-DCC","KPF-DCC with K7"];
        failureBank = [uniformFailureTrajectory,singleFailureTrajectory, ...
            ensembleFailureTrajectory];
        serviceBank = [uniformServiceTrajectory,singleServiceTrajectory, ...
            ensembleServiceTrajectory];
        for armIndex = 1:3
            rows = trajectoryRow+(1:windowCount);
            TrajectoryScenario(rows)=scenarioRow;
            TrajectoryArm(rows)=armNames(armIndex);
            TrajectoryTime(rows)=anchorTimes(anchorIndex)+minutes(sequenceMinutes(:));
            TrajectoryFailure(rows)=failureBank(:,armIndex);
            TrajectoryServiceLoss(rows)=serviceBank(:,armIndex);
            trajectoryRow=trajectoryRow+windowCount;
        end
        fprintf('%3d/%3d | %s | U %.3f/%.3f S %.3f/%.3f K7 %.3f/%.3f\n', ...
            scenarioRow,scenarioCount,triggerLabels{triggerIndex}, ...
            UniformFailure(scenarioRow),UniformServiceLoss(scenarioRow), ...
            SingleKPFFailure(scenarioRow),SingleKPFServiceLoss(scenarioRow), ...
            EnsembleK7Failure(scenarioRow),EnsembleK7ServiceLoss(scenarioRow));
    end
end
assert(scenarioRow==scenarioCount && trajectoryRow==trajectoryRowCount);

SingleFailureImprovement = UniformFailure-SingleKPFFailure;
SingleServiceImprovement = UniformServiceLoss-SingleKPFServiceLoss;
EnsembleFailureImprovement = UniformFailure-EnsembleK7Failure;
EnsembleServiceImprovement = UniformServiceLoss-EnsembleK7ServiceLoss;
SingleFailureAUCImprovement = UniformFailureAUC-SingleFailureAUC;
SingleServiceAUCImprovement = UniformServiceAUC-SingleServiceAUC;
EnsembleFailureAUCImprovement = UniformFailureAUC-EnsembleFailureAUC;
EnsembleServiceAUCImprovement = UniformServiceAUC-EnsembleServiceAUC;
SingleEitherAdverse = SingleFailureImprovement < -numericalTolerance | ...
    SingleServiceImprovement < -numericalTolerance;
SingleJointAdverse = SingleFailureImprovement < -numericalTolerance & ...
    SingleServiceImprovement < -numericalTolerance;
EnsembleEitherAdverse = EnsembleFailureImprovement < -numericalTolerance | ...
    EnsembleServiceImprovement < -numericalTolerance;
EnsembleJointAdverse = EnsembleFailureImprovement < -numericalTolerance & ...
    EnsembleServiceImprovement < -numericalTolerance;

scenarioTable = table(Network,AnchorTime,EndTime,SampleMinutes,WindowCount,Trigger, ...
    InitialFailureCount,UniformFailure,UniformServiceLoss,SingleKPFFailure, ...
    SingleKPFServiceLoss,EnsembleK7Failure,EnsembleK7ServiceLoss, ...
    UniformFailureAUC,UniformServiceAUC,SingleFailureAUC,SingleServiceAUC, ...
    EnsembleFailureAUC,EnsembleServiceAUC,SingleFailureImprovement, ...
    SingleServiceImprovement,EnsembleFailureImprovement, ...
    EnsembleServiceImprovement,SingleFailureAUCImprovement, ...
    SingleServiceAUCImprovement,EnsembleFailureAUCImprovement, ...
    EnsembleServiceAUCImprovement,SingleEitherAdverse,SingleJointAdverse, ...
    EnsembleEitherAdverse,EnsembleJointAdverse,SingleActions,SingleUsedBudget, ...
    SingleAbstentions,SingleRuntimeSeconds,EnsembleActions,EnsembleUsedBudget, ...
    EnsembleAbstentions,EnsembleRuntimeSeconds,MaximumInputTotalODMismatch);
trajectoryTable = table(TrajectoryScenario,TrajectoryArm,TrajectoryTime, ...
    TrajectoryFailure,TrajectoryServiceLoss);

summary = struct();
summary.Protocol='sequential-measured-od-k7-v1';
summary.RunMode=runMode;
summary.Network=networkLabel;
summary.NodeCount=nodeCount;
summary.AnchorCount=anchorCount;
summary.ScenarioCount=scenarioCount;
summary.SampleMinutes=sampleMinutes;
summary.WindowCount=windowCount;
summary.SequenceMinutes=sequenceMinutes;
summary.UniformFailure=mean(UniformFailure);
summary.UniformServiceLoss=mean(UniformServiceLoss);
summary.SingleFailureBenefit=mean(SingleFailureImprovement);
summary.SingleServiceBenefit=mean(SingleServiceImprovement);
summary.EnsembleFailureBenefit=mean(EnsembleFailureImprovement);
summary.EnsembleServiceBenefit=mean(EnsembleServiceImprovement);
summary.SingleFailureAUCBenefit=mean(SingleFailureAUCImprovement);
summary.SingleServiceAUCBenefit=mean(SingleServiceAUCImprovement);
summary.EnsembleFailureAUCBenefit=mean(EnsembleFailureAUCImprovement);
summary.EnsembleServiceAUCBenefit=mean(EnsembleServiceAUCImprovement);
summary.SingleEitherAdverseCount=sum(SingleEitherAdverse);
summary.SingleJointAdverseCount=sum(SingleJointAdverse);
summary.EnsembleEitherAdverseCount=sum(EnsembleEitherAdverse);
summary.EnsembleJointAdverseCount=sum(EnsembleJointAdverse);
summary.SingleActionScenarioCount=sum(SingleActions>0);
summary.EnsembleActionScenarioCount=sum(EnsembleActions>0);
summary.SingleMeanRuntimeSeconds=mean(SingleRuntimeSeconds);
summary.EnsembleMeanRuntimeSeconds=mean(EnsembleRuntimeSeconds);
summary.MaximumInputTotalODMismatch=max(MaximumInputTotalODMismatch);
summary.SourceArchiveSHA256=localSHA256(sourceArchive);
summary.ProtocolSHA256=expected.Protocol;
summary.SequenceCoreSHA256=expected.SequenceCore;
summary.UtilitySHA256=expected.Utility;
summary.SingleAudit=singleAuditTotal;
summary.EnsembleAudit=ensembleAuditTotal;
summary.SoftwarePass=summary.MaximumInputTotalODMismatch<=100*numericalTolerance && ...
    localAuditPass(singleAuditTotal,numericalTolerance) && ...
    localAuditPass(ensembleAuditTotal,numericalTolerance) && ...
    ensembleAuditTotal.EnsembleScreenFieldCount==7 && ...
    all(isfinite([UniformFailure;UniformServiceLoss;SingleKPFFailure; ...
    SingleKPFServiceLoss;EnsembleK7Failure;EnsembleK7ServiceLoss]));

outputDirectory = fullfile(packageRoot,'tests','output','dynamic_od', ...
    runMode,lower(networkLabel));
assert(~isfolder(outputDirectory),'Output already exists; refusing to overwrite.');
mkdir(outputDirectory);
writetable(scenarioTable,fullfile(outputDirectory,'scenario_results.csv'));
writetable(trajectoryTable,fullfile(outputDirectory,'trajectory_results.csv'));
save(fullfile(outputDirectory,'sequential_measured_od_k7_result.mat'), ...
    'scenarioTable','trajectoryTable','summary','anchorTimes','sequenceMinutes','-v7.3');
fid=fopen(fullfile(outputDirectory,'summary.json'),'w'); assert(fid>=0);
cleanup=onCleanup(@()fclose(fid));
fprintf(fid,'%s\n',jsonencode(summary,PrettyPrint=true)); clear cleanup;
fprintf('Single adverse   : %d/%d\n',summary.SingleEitherAdverseCount,scenarioCount);
fprintf('K7 adverse       : %d/%d\n',summary.EnsembleEitherAdverseCount,scenarioCount);
fprintf('Software pass    : %d\n',summary.SoftwarePass);
assert(summary.SoftwarePass,'Sequential measured-OD software gate failed.');
end

function [failureTrajectory,serviceTrajectory] = deterministicMeasuredSequence( ...
    adjacency,demandSequence,capacity,initialFailureMask,totalDemand,tolerance)
windowCount=size(demandSequence,3);
failureTrajectory=zeros(windowCount,1);
serviceTrajectory=zeros(windowCount,1);
failureMask=logical(initialFailureMask(:));
for windowIndex=1:windowCount
    [failureMask,servedDemand]=settleMeasuredWindow(adjacency, ...
        demandSequence(:,:,windowIndex),capacity,failureMask,tolerance);
    failureTrajectory(windowIndex)=mean(failureMask);
    serviceTrajectory(windowIndex)=1-servedDemand/max(totalDemand,eps);
end
end

function [failureTrajectory,serviceTrajectory] = resumeMeasuredSequence( ...
    adjacency,demandSequence,initialResult,totalDemand,tolerance)
windowCount=size(demandSequence,3);
failureTrajectory=zeros(windowCount,1);
serviceTrajectory=zeros(windowCount,1);
failureTrajectory(1)=initialResult.TotalFailureCount/size(adjacency,1);
serviceTrajectory(1)=1-initialResult.FinalServedDemandFraction;
failureMask=logical(initialResult.FinalFailureMask(:));
capacity=double(initialResult.FinalCapacity(:));
assert(abs(mean(failureMask)-failureTrajectory(1))<=tolerance);
for windowIndex=2:windowCount
    [failureMask,servedDemand]=settleMeasuredWindow(adjacency, ...
        demandSequence(:,:,windowIndex),capacity,failureMask,tolerance);
    failureTrajectory(windowIndex)=mean(failureMask);
    serviceTrajectory(windowIndex)=1-servedDemand/max(totalDemand,eps);
end
end

function [failureMask,servedDemand] = settleMeasuredWindow( ...
    adjacency,demand,capacity,failureMask,tolerance)
activeMask=~logical(failureMask(:));
threshold=double(capacity(:))+tolerance.*max(double(capacity(:)),1);
roundCount=0;
while true
    [load,~,~,servedDemand]=step21_cascade_utils('state_load', ...
        adjacency,demand,activeMask);
    newlyFailed=activeMask & load>threshold;
    if ~any(newlyFailed), break; end
    failureMask(newlyFailed)=true;
    activeMask(newlyFailed)=false;
    roundCount=roundCount+1;
    assert(roundCount<=numel(activeMask));
end
end

function [times,paths] = indexNativeFiles(files,archiveFolder)
names={files.name}.'; times=NaT(numel(names),1); paths=cell(numel(names),1);
for k=1:numel(names)
    token=regexp(names{k},'(\d{8})-(\d{4})\.txt$','tokens','once');
    assert(~isempty(token));
    times(k)=datetime([token{1} token{2}],'InputFormat','yyyyMMddHHmm');
    paths{k}=fullfile(archiveFolder,names{k});
end
[times,order]=sort(times); paths=paths(order);
assert(numel(unique(times))==numel(times));
end

function invalid = knownInvalidGeantTimestamp(times)
invalid=false(size(times));
intervals = [ ...
    datetime(2005,5,4,15,0,0), datetime(2005,5,4,15,15,0); ...
    datetime(2005,5,19,10,0,0), datetime(2005,5,19,16,30,0); ...
    datetime(2005,5,27,17,0,0), datetime(2005,5,27,17,45,0); ...
    datetime(2005,5,31,15,45,0),datetime(2005,5,31,15,45,0); ...
    datetime(2005,5,31,18,45,0),datetime(2005,5,31,19,0,0); ...
    datetime(2005,6,28,16,15,0),datetime(2005,7,3,10,45,0); ...
    datetime(2005,7,24,5,30,0),datetime(2005,7,25,14,30,0); ...
    datetime(2005,8,31,8,0,0),datetime(2005,8,31,23,45,0)];
for k=1:size(intervals,1)
    invalid = invalid | (times>=intervals(k,1) & times<=intervals(k,2));
end
end

function [anchors,indices] = selectAnchors(times,horizons,runMode,allowed)
valid=false(size(times));
for k=1:numel(times)
    if ~allowed(k), continue; end
    future=times(k)+minutes(horizons);
    [present,locations]=ismember(future,times);
    valid(k)=all(present) && all(allowed(locations(present)));
end
validIndices=find(valid); assert(~isempty(validIndices));
if strcmp(runMode,'smoke'), count=min(2,numel(validIndices));
else, count=min(24,numel(validIndices)); end
selection=unique(round(linspace(1,numel(validIndices),count)),'stable');
indices=validIndices(selection); anchors=times(indices);
assert(numel(indices)==count);
end

function matrix = parseNativeDemand(filePath,nodeID)
fileText=fileread(filePath);
tokens=regexp(fileText,['(?m)^\s+\S+\s+\(\s+(\S+)\s+(\S+)\s+\)\s+' ...
    '\S+\s+([0-9eE+\-.]+)\s+UNLIMITED\s*$'],'tokens');
nodeCount=numel(nodeID); matrix=zeros(nodeCount);
lookup=containers.Map(nodeID,num2cell(1:nodeCount));
for k=1:numel(tokens)
    source=tokens{k}{1}; target=tokens{k}{2}; value=str2double(tokens{k}{3});
    assert(isKey(lookup,source)&&isKey(lookup,target)&&isfinite(value)&&value>=0);
    matrix(lookup(source),lookup(target))=value;
end
assert(sum(matrix,'all')>0,'No positive demands were parsed from %s.',filePath);
end

function pairs = unorderedPairs(directed,pairSource,pairTarget)
forward=sub2ind(size(directed),pairSource,pairTarget);
reverse=sub2ind(size(directed),pairTarget,pairSource);
pairs=double(directed(forward)+directed(reverse)); pairs=pairs(:);
end

function matrix = pairVectorToMatrix(pairs,forward,reverse,nodeCount)
matrix=zeros(nodeCount); matrix(forward)=pairs; matrix(reverse)=pairs;
end

function [pairDemand,demandMatrix] = perturbRealDemand(basePairDemand,nodeSignal,eta, ...
    pairSource,pairTarget,forwardLinearIndex,reverseLinearIndex,nodeCount)
nodeMultiplier=1+eta*double(nodeSignal(:)); assert(all(nodeMultiplier>0));
pairDemand=double(basePairDemand(:)).*nodeMultiplier(pairSource).*nodeMultiplier(pairTarget);
pairDemand=pairDemand.*sum(basePairDemand)./sum(pairDemand);
demandMatrix=pairVectorToMatrix(pairDemand,forwardLinearIndex, ...
    reverseLinearIndex,nodeCount);
end

function targetSignals = mapSignalsVariableSize(adjacency,sourceSignalTemplates, ...
    sourceClusterID,sourceClusterLabels,targetGroupID,snapshotIndices,snapshotPermutation)
nodeCount=numel(targetGroupID); snapshotCount=numel(snapshotIndices);
signalCount=size(sourceSignalTemplates,3); groupCount=numel(sourceClusterLabels);
targetSignals=zeros(nodeCount,snapshotCount,signalCount);
for snapshotIndex=1:snapshotCount
    sourceTimeIndex=snapshotIndices(snapshotIndex);
    for groupIndex=1:groupCount
        sourceGroupIndex=snapshotPermutation(snapshotIndex,groupIndex);
        sourceNodes=find(sourceClusterID==sourceClusterLabels(sourceGroupIndex));
        targetNodes=fiedlerOrderWithinGroup(adjacency,find(targetGroupID==groupIndex));
        sourcePosition=linspace(0,1,numel(sourceNodes));
        targetPosition=linspace(0,1,numel(targetNodes));
        for signalIndex=1:signalCount
            values=double(sourceSignalTemplates(sourceNodes,sourceTimeIndex,signalIndex));
            if isscalar(sourceNodes)
                mapped=repmat(values,numel(targetNodes),1);
            else
                mapped=interp1(sourcePosition,values(:),targetPosition,'linear').';
            end
            targetSignals(targetNodes,snapshotIndex,signalIndex)=mapped(:);
        end
    end
end
end

function orderedNodes = fiedlerOrderWithinGroup(adjacency,groupNodes)
groupNodes=double(groupNodes(:));
if numel(groupNodes)<=1, orderedNodes=groupNodes; return; end
L=diag(sum(double(adjacency),2))-double(adjacency); [V,D]=eig(L);
[eigenvalues,order]=sort(real(diag(D)),'ascend'); V=real(V(:,order));
if numel(eigenvalues)<2||eigenvalues(2)<=1e-10
    orderedNodes=sort(groupNodes); return;
end
fiedler=V(:,2); [~,pivot]=max(abs(fiedler));
if fiedler(pivot)<0, fiedler=-fiedler; end
[~,fullOrder]=sortrows([fiedler,(1:size(adjacency,1)).'],[1 2]);
orderedNodes=fullOrder(ismember(fullOrder,groupNodes));
end

function [lookup,bundleCount] = localBuildBundleLookup(groupID)
groups=unique(groupID,'sorted'); assert(isequal(groups(:),(1:4).'));
lookup=zeros(4); bundleCount=0;
for firstIndex=1:4
    for secondIndex=firstIndex:4
        bundleCount=bundleCount+1;
        lookup(firstIndex,secondIndex)=bundleCount;
        lookup(secondIndex,firstIndex)=bundleCount;
    end
end
end

function total = initializeAuditTotal()
sumFields={'UnsafeThreeGraphActionCount','ServiceCertificateViolationCount', ...
    'PreTriggerServiceCertificateViolationCount', ...
    'ServiceCertificateReproducibilityMismatchCount', ...
    'CandidateReproducibilityMismatchCount','GraphRiskReproducibilityMismatchCount', ...
    'TopologyCoherenceEvaluationCount','RandomLikeEvaluationCount', ...
    'TopologyCoherenceReproducibilityMismatchCount', ...
    'FilteredSpatialViewOneCandidateCount','SpatialViewOneSelectionViolationCount', ...
    'RandomLikePreinitialAbstentionCount','EnsembleScreenEvaluationCount', ...
    'EnsembleRejectedCandidateCount'};
maxFields={'MaximumCumulativeBudgetExcess','MaximumRoundBudgetMismatch', ...
    'MaximumSymmetryMismatch','MaximumDiagonalMismatch','MaximumTotalODMismatch', ...
    'EnsembleScreenFieldCount','EnsembleMaximumFailureExcess', ...
    'EnsembleMaximumServiceExcess'};
total=struct();
for k=1:numel(sumFields), total.(sumFields{k})=0; end
for k=1:numel(maxFields), total.(maxFields{k})=0; end
total.MinimumDemandEntry=inf;
end

function total = updateAuditTotal(total,audit)
sumFields={'UnsafeThreeGraphActionCount','ServiceCertificateViolationCount', ...
    'PreTriggerServiceCertificateViolationCount', ...
    'ServiceCertificateReproducibilityMismatchCount', ...
    'CandidateReproducibilityMismatchCount','GraphRiskReproducibilityMismatchCount', ...
    'TopologyCoherenceEvaluationCount','RandomLikeEvaluationCount', ...
    'TopologyCoherenceReproducibilityMismatchCount', ...
    'FilteredSpatialViewOneCandidateCount','SpatialViewOneSelectionViolationCount', ...
    'RandomLikePreinitialAbstentionCount','EnsembleScreenEvaluationCount', ...
    'EnsembleRejectedCandidateCount'};
maxFields={'MaximumCumulativeBudgetExcess','MaximumRoundBudgetMismatch', ...
    'MaximumSymmetryMismatch','MaximumDiagonalMismatch','MaximumTotalODMismatch', ...
    'EnsembleScreenFieldCount','EnsembleMaximumFailureExcess', ...
    'EnsembleMaximumServiceExcess'};
for k=1:numel(sumFields)
    total.(sumFields{k})=total.(sumFields{k})+double(audit.(sumFields{k}));
end
for k=1:numel(maxFields)
    total.(maxFields{k})=max(total.(maxFields{k}),double(audit.(maxFields{k})));
end
total.MinimumDemandEntry=min(total.MinimumDemandEntry,double(audit.MinimumDemandEntry));
end

function passed = localAuditPass(audit,tolerance)
passed = audit.UnsafeThreeGraphActionCount==0 && ...
    audit.ServiceCertificateViolationCount==0 && ...
    audit.PreTriggerServiceCertificateViolationCount==0 && ...
    audit.ServiceCertificateReproducibilityMismatchCount==0 && ...
    audit.CandidateReproducibilityMismatchCount==0 && ...
    audit.GraphRiskReproducibilityMismatchCount==0 && ...
    audit.TopologyCoherenceReproducibilityMismatchCount==0 && ...
    audit.SpatialViewOneSelectionViolationCount==0 && ...
    audit.MaximumCumulativeBudgetExcess<=tolerance && ...
    audit.MaximumRoundBudgetMismatch<=tolerance && ...
    audit.MaximumSymmetryMismatch<=tolerance && ...
    audit.MaximumDiagonalMismatch<=tolerance && ...
    audit.MinimumDemandEntry>=-10*tolerance && ...
    audit.MaximumTotalODMismatch<=100*tolerance;
end

function digest = localSHA256(path)
assert(isfile(path));
[status,commandOutput]=system(sprintf('certutil -hashfile "%s" SHA256',path));
assert(status==0);
tokens=regexp(upper(commandOutput),'[0-9A-F]{64}','match');
assert(isscalar(tokens)); digest=tokens{1};
end

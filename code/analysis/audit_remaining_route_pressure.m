%% FROZEN AUDIT: inherited-damage route-pressure predictor
% Primary, outcome-blind mechanism metric:
%   E(M,D) = mean_{i notin M} max(L_i(M,D)/C_i - 1, 0)
%   DeltaE = E(M,D_cluster) - E(M,D_independent)
% The script asks whether DeltaE predicts the terminal failure contrast
% (cluster continuation minus independent continuation) after the same
% inherited damage mask. No controller, cascade, capacity or source data
% are modified.

clearvars; clc;

scriptDir = fileparts(mfilename('fullpath'));
packageDir = fileparts(fileparts(scriptDir));
inputDir = fullfile(packageDir, 'data', 'inputs');
step19File = fullfile(inputDir, ...
    'Step19_multinode_trigger_postforcing_causal_test.mat');
step18File = fullfile(inputDir, ...
    'Step18_five_signal_source_ablation_cascade.mat');
step14File = fullfile(inputDir, ...
    'Step14_OD_demand_injection_and_routing_response.mat');
outDir = fullfile(packageDir, 'results', 'mechanism', 'route_pressure');
if ~isfolder(outDir), mkdir(outDir); end
partialDir = fullfile(outDir, 'network_parts');
if ~isfolder(partialDir), mkdir(partialDir); end

s19 = load(step19File, 'naturalInitialFailureMasks', ...
    'naturalTotalFailureCount', 'networkAdjacency', 'networkCapacity', ...
    'targetClusterAssignments', 'snapshotIndices', ...
    'snapshotClusterPermutation', 'topologyLabels', ...
    'selectedRealizationIndices');
s18 = load(step18File, 'analysisConfiguration');
s14 = load(step14File, 'rankMatchedSourceTemplates', 'sourceClusterID');

eta = 0.20;
mappingIndex = double(s18.analysisConfiguration.HighResponseMappingIndex);
sourceTemplates = cat(3, ...
    double(s14.rankMatchedSourceTemplates(:, :, 3)), ... % independent
    double(s14.rankMatchedSourceTemplates(:, :, 4)));    % cluster
sourceClusterID = double(s14.sourceClusterID(:));
sourceClusterLabels = unique(sourceClusterID, 'sorted');
snapshotIndices = double(s19.snapshotIndices(:).');
snapshotPermutation = double(s19.snapshotClusterPermutation);
topologyLabels = cellstr(string(s19.topologyLabels(:)));

nTopology = size(s19.networkAdjacency, 1);
nRealization = size(s19.networkAdjacency, 2);
nSnapshot = numel(snapshotIndices);
nTrigger = 2;
nRow = nTopology * nRealization * nSnapshot * nTrigger;

Topology = strings(nRow, 1);
Realization = zeros(nRow, 1);
NetworkID = strings(nRow, 1);
SnapshotRank = zeros(nRow, 1);
TriggerIndex = zeros(nRow, 1);
Trigger = strings(nRow, 1);
InitialFailureCount = zeros(nRow, 1);
OutcomeDeltaPP = zeros(nRow, 1);
PressureIndependent = zeros(nRow, 1);
PressureCluster = zeros(nRow, 1);
DeltaPressure = zeros(nRow, 1);
OverloadFractionIndependent = zeros(nRow, 1);
OverloadFractionCluster = zeros(nRow, 1);
DeltaOverloadFraction = zeros(nRow, 1);
MeanUtilizationIndependent = zeros(nRow, 1);
MeanUtilizationCluster = zeros(nRow, 1);
DeltaMeanUtilization = zeros(nRow, 1);

row = 0;
for ti = 1:nTopology
    for ri = 1:nRealization
        networkLinearIndex = (ti-1)*nRealization+ri;
        rowsPerNetwork = nSnapshot*nTrigger;
        row = (networkLinearIndex-1)*rowsPerNetwork;
        partialFile = fullfile(partialDir, sprintf('%02d_%s_%02d.csv', ...
            networkLinearIndex, topologyLabels{ti}, ...
            s19.selectedRealizationIndices(ri)));
        if isfile(partialFile)
            fprintf('Reusing sealed part %s realization %d (%d/%d networks).\n', ...
                topologyLabels{ti}, s19.selectedRealizationIndices(ri), ...
                networkLinearIndex, nTopology*nRealization);
            continue;
        end
        rowStart = row+1;
        A = logical(s19.networkAdjacency{ti, ri});
        n = size(A, 1);
        C = double(s19.networkCapacity{ti, ri}(:));
        [pairSource, pairTarget] = allUnorderedPairs(n);
        pairCount = numel(pairSource);
        groupID = double(getHighResponseAssignment( ...
            s19.targetClusterAssignments, ti, ri, mappingIndex));
        targetSignals = mapSourceSignals(sourceTemplates, ...
            sourceClusterID, sourceClusterLabels, groupID(:), ...
            snapshotIndices, snapshotPermutation);
        masks = logical(s19.naturalInitialFailureMasks{ti, ri});

        for si = 1:nSnapshot
            demandMatrices = zeros(n, n, 2);
            for fi = 1:2
                pairDemand = buildFixedTotalDemand( ...
                    targetSignals(:, si, fi), eta, pairSource, ...
                    pairTarget, pairCount);
                demandMatrices(:,:,fi) = pairVectorToMatrix( ...
                    pairDemand, pairSource, pairTarget, n);
            end

            for tr = 1:nTrigger
                row = row + 1;
                M = masks(:, tr, si);
                active = ~M;
                activeID = find(active);
                pressure = zeros(2,1);
                overloadFraction = zeros(2,1);
                meanUtilization = zeros(2,1);
                for fi = 1:2
                    if isempty(activeID)
                        activeLoad = zeros(0,1);
                    else
                        activeLoad = weightedTransitLoad( ...
                            A(activeID,activeID), ...
                            demandMatrices(activeID,activeID,fi));
                    end
                    utilization = activeLoad ./ max(C(activeID), eps);
                    pressure(fi) = meanOrZero(max(utilization - 1, 0));
                    overloadFraction(fi) = meanOrZero(utilization > 1 + 1e-10);
                    meanUtilization(fi) = meanOrZero(utilization);
                end

                Topology(row) = string(topologyLabels{ti});
                Realization(row) = double(s19.selectedRealizationIndices(ri));
                NetworkID(row) = Topology(row) + "_" + sprintf('%02d', Realization(row));
                SnapshotRank(row) = si;
                TriggerIndex(row) = tr;
                if tr == 1, Trigger(row) = "Independent"; else, Trigger(row) = "Cluster"; end
                InitialFailureCount(row) = sum(M);
                OutcomeDeltaPP(row) = 100 * ( ...
                    double(s19.naturalTotalFailureCount(ti,ri,tr,3,si)) - ...
                    double(s19.naturalTotalFailureCount(ti,ri,tr,2,si))) / n;
                PressureIndependent(row) = pressure(1);
                PressureCluster(row) = pressure(2);
                DeltaPressure(row) = pressure(2)-pressure(1);
                OverloadFractionIndependent(row) = overloadFraction(1);
                OverloadFractionCluster(row) = overloadFraction(2);
                DeltaOverloadFraction(row) = overloadFraction(2)-overloadFraction(1);
                MeanUtilizationIndependent(row) = meanUtilization(1);
                MeanUtilizationCluster(row) = meanUtilization(2);
                DeltaMeanUtilization(row) = meanUtilization(2)-meanUtilization(1);
            end
        end
        partRows = rowStart:row;
        Tpart = table(Topology(partRows), Realization(partRows), ...
            NetworkID(partRows), SnapshotRank(partRows), ...
            TriggerIndex(partRows), Trigger(partRows), ...
            InitialFailureCount(partRows), OutcomeDeltaPP(partRows), ...
            PressureIndependent(partRows), PressureCluster(partRows), ...
            DeltaPressure(partRows), ...
            OverloadFractionIndependent(partRows), ...
            OverloadFractionCluster(partRows), ...
            DeltaOverloadFraction(partRows), ...
            MeanUtilizationIndependent(partRows), ...
            MeanUtilizationCluster(partRows), ...
            DeltaMeanUtilization(partRows), ...
            'VariableNames', {'Topology','Realization','NetworkID', ...
            'SnapshotRank','TriggerIndex','Trigger','InitialFailureCount', ...
            'OutcomeDeltaPP','PressureIndependent','PressureCluster', ...
            'DeltaPressure','OverloadFractionIndependent', ...
            'OverloadFractionCluster','DeltaOverloadFraction', ...
            'MeanUtilizationIndependent','MeanUtilizationCluster', ...
            'DeltaMeanUtilization'});
        writetable(Tpart, partialFile);
        fprintf('Finished and sealed %s realization %d (%d/%d networks).\n', ...
            topologyLabels{ti}, s19.selectedRealizationIndices(ri), ...
            networkLinearIndex, nTopology*nRealization);
    end
end

partFiles = dir(fullfile(partialDir, '*.csv'));
assert(numel(partFiles)==nTopology*nRealization, ...
    'Expected %d sealed network parts, found %d.', ...
    nTopology*nRealization, numel(partFiles));
[~,partOrder] = sort({partFiles.name});
partFiles = partFiles(partOrder);
T = readtable(fullfile(partFiles(1).folder,partFiles(1).name), ...
    'TextType','string');
for partIndex=2:numel(partFiles)
    T = [T; readtable(fullfile(partFiles(partIndex).folder, ...
        partFiles(partIndex).name),'TextType','string')]; %#ok<AGROW>
end
assert(height(T)==nRow);
writetable(T, fullfile(outDir, 'remaining_route_pressure_scenarios.csv'));

% Primary association and prespecified diagnostics.
y = T.OutcomeDeltaPP;
x = T.DeltaPressure;
rPearson = localPearson(x,y);
rSpearman = localSpearman(x,y);
informative = abs(x)>1e-14 & abs(y)>1e-14;
directionAccuracy = mean(sign(x(informative))==sign(y(informative)));
coverage = mean(informative);
balancedAccuracy = localBalancedAccuracy(y, x);
auc = localAUC(y>0, x, y~=0);

isCluster = double(T.TriggerIndex==2);
isWS = double(T.Topology=="WS");
isBA = double(T.Topology=="BA");
countFrac = T.InitialFailureCount/100;
snapshotZ = (T.SnapshotRank-mean(T.SnapshotRank))/std(T.SnapshotRank);
X0 = [ones(height(T),1), isCluster, countFrac, countFrac.^2, ...
    isWS, isBA, snapshotZ];
X1 = [X0, x];
[b0,r20] = fitOLS(X0,y);
[b1,r21] = fitOLS(X1,y);

% Leave-one-network-out predictions: identical base/full specifications,
% fitted only on the other networks. This checks out-of-network increment.
networkIDs = unique(T.NetworkID,'stable');
pred0 = nan(height(T),1); pred1 = nan(height(T),1);
for ni = 1:numel(networkIDs)
    test = T.NetworkID==networkIDs(ni);
    train = ~test;
    bb0 = X0(train,:)\y(train);
    bb1 = X1(train,:)\y(train);
    pred0(test) = X0(test,:)*bb0;
    pred1(test) = X1(test,:)*bb1;
end
cvR2Base = 1-sum((y-pred0).^2)/sum((y-mean(y)).^2);
cvR2Full = 1-sum((y-pred1).^2)/sum((y-mean(y)).^2);
cvRMSEBase = sqrt(mean((y-pred0).^2));
cvRMSEFull = sqrt(mean((y-pred1).^2));
cvDirectionBase = mean(sign(pred0(y~=0))==sign(y(y~=0)));
cvDirectionFull = mean(sign(pred1(y~=0))==sign(y(y~=0)));

% Network-block bootstrap CIs, fixed seed.
rng(20261124,'twister');
B = 2000;
boot = nan(B,5); % Pearson, Spearman, direction, beta, delta R2
for bi = 1:B
    sampled = networkIDs(randi(numel(networkIDs),numel(networkIDs),1));
    idx = [];
    for ni = 1:numel(sampled)
        idx = [idx; find(T.NetworkID==sampled(ni))]; %#ok<AGROW>
    end
    xb=x(idx); yb=y(idx); X0b=X0(idx,:); X1b=X1(idx,:);
    infb=abs(xb)>1e-14 & abs(yb)>1e-14;
    [~,r2b0]=fitOLS(X0b,yb); [bb1,r2b1]=fitOLS(X1b,yb);
    boot(bi,:)=[localPearson(xb,yb),localSpearman(xb,yb), ...
        mean(sign(xb(infb))==sign(yb(infb))),bb1(end),r2b1-r2b0];
end
ci=quantile(boot,[0.025,0.975],1);

% Within-network permutation test for the primary Pearson association.
P=2000; permR=zeros(P,1);
for pi=1:P
    xp=x;
    for ni=1:numel(networkIDs)
        ids=find(T.NetworkID==networkIDs(ni));
        xp(ids)=xp(ids(randperm(numel(ids))));
    end
    permR(pi)=localPearson(xp,y);
end
permutationP=(1+sum(abs(permR)>=abs(rPearson)))/(P+1);

fid=fopen(fullfile(outDir,'remaining_route_pressure_summary.txt'),'w');
cleanup=onCleanup(@() fclose(fid));
fprintf(fid,'Frozen primary metric: mean positive capacity-normalized excess after inherited-mask rerouting.\n');
fprintf(fid,'Rows: %d; networks: %d; snapshots per trigger/network: %d\n',height(T),numel(networkIDs),nSnapshot);
fprintf(fid,'Pearson r: %.6f [network-bootstrap 95%% %.6f, %.6f]\n',rPearson,ci(1,1),ci(2,1));
fprintf(fid,'Spearman rho: %.6f [network-bootstrap 95%% %.6f, %.6f]\n',rSpearman,ci(1,2),ci(2,2));
fprintf(fid,'Direction accuracy (nonzero x,y): %.6f [95%% %.6f, %.6f]; coverage %.6f\n',directionAccuracy,ci(1,3),ci(2,3),coverage);
fprintf(fid,'Balanced accuracy (positive vs negative outcome, zero excluded): %.6f\n',balancedAccuracy);
fprintf(fid,'AUROC (positive vs negative outcome, zero excluded): %.6f\n',auc);
fprintf(fid,'Pressure coefficient: %.6f pp/unit [95%% %.6f, %.6f]\n',b1(end),ci(1,4),ci(2,4));
fprintf(fid,'Adjusted R2 base/full/increment: %.6f / %.6f / %.6f [increment 95%% %.6f, %.6f]\n',r20,r21,r21-r20,ci(1,5),ci(2,5));
fprintf(fid,'LOO-network CV R2 base/full: %.6f / %.6f\n',cvR2Base,cvR2Full);
fprintf(fid,'LOO-network CV RMSE base/full: %.6f / %.6f pp\n',cvRMSEBase,cvRMSEFull);
fprintf(fid,'LOO-network direction accuracy base/full: %.6f / %.6f\n',cvDirectionBase,cvDirectionFull);
fprintf(fid,'Within-network permutation P (two-sided Pearson): %.8f\n',permutationP);
fprintf(fid,'Secondary diagnostic Pearson, overload-count fraction: %.6f\n',localPearson(T.DeltaOverloadFraction,y));
fprintf(fid,'Secondary diagnostic Pearson, mean utilization: %.6f\n',localPearson(T.DeltaMeanUtilization,y));
disp(fileread(fullfile(outDir,'remaining_route_pressure_summary.txt')));

function value=meanOrZero(x)
if isempty(x), value=0; else, value=mean(x); end
end

function [pairSource,pairTarget]=allUnorderedPairs(n)
pairCount=n*(n-1)/2; pairSource=zeros(pairCount,1); pairTarget=zeros(pairCount,1); p=0;
for s=1:n-1
    for t=s+1:n, p=p+1; pairSource(p)=s; pairTarget(p)=t; end
end
end

function matrix=pairVectorToMatrix(pairs,pairSource,pairTarget,n)
matrix=zeros(n); f=sub2ind([n n],pairSource,pairTarget); r=sub2ind([n n],pairTarget,pairSource);
matrix(f)=pairs; matrix(r)=pairs;
end

function assignment=getHighResponseAssignment(assignments,ti,ri,mi)
if ndims(assignments)>=4, assignment=assignments{ti,ri,mi,1}; else, assignment=assignments{ti,ri,mi}; end
end

function targetSignals=mapSourceSignals(sourceTemplates,sourceClusterID,sourceClusterLabels,targetGroupID,snapshotIndices,snapshotPermutation)
[n,~,signalCount]=size(sourceTemplates); nSnapshot=numel(snapshotIndices); clusterCount=numel(sourceClusterLabels);
targetSignals=zeros(n,nSnapshot,signalCount);
for si=1:nSnapshot
    for tg=1:clusterCount
        sc=snapshotPermutation(si,tg); sourceNodes=find(sourceClusterID==sourceClusterLabels(sc)); targetNodes=find(targetGroupID==tg);
        for sig=1:signalCount
            targetSignals(targetNodes,si,sig)=sourceTemplates(sourceNodes,snapshotIndices(si),sig);
        end
    end
end
end

function pairVector=buildFixedTotalDemand(nodeSignal,eta,pairSource,pairTarget,pairCount)
m=1+eta*nodeSignal(:); pairVector=m(pairSource).*m(pairTarget); pairVector=pairVector*(pairCount/sum(pairVector));
end

function nodeLoad=weightedTransitLoad(adjacency,demandMatrix)
% Exact load calculation used by the frozen cascade engine.
nodeCount=size(adjacency,1); nodeLoad=zeros(nodeCount,1); if nodeCount==0, return; end
neighborList=cell(nodeCount,1); for i=1:nodeCount, neighborList{i}=find(adjacency(i,:)); end
for sourceNode=1:nodeCount
    predecessorList=cell(nodeCount,1); shortestPathCount=zeros(nodeCount,1); shortestPathCount(sourceNode)=1;
    distance=-ones(nodeCount,1); distance(sourceNode)=0; queue=zeros(nodeCount,1); stack=zeros(nodeCount,1);
    queueHead=1; queueTail=1; stackSize=0; queue(1)=sourceNode;
    while queueHead<=queueTail
        currentNode=queue(queueHead); queueHead=queueHead+1; stackSize=stackSize+1; stack(stackSize)=currentNode;
        currentNeighbors=neighborList{currentNode};
        for jj=1:numel(currentNeighbors)
            nextNode=currentNeighbors(jj);
            if distance(nextNode)<0, distance(nextNode)=distance(currentNode)+1; queueTail=queueTail+1; queue(queueTail)=nextNode; end
            if distance(nextNode)==distance(currentNode)+1
                shortestPathCount(nextNode)=shortestPathCount(nextNode)+shortestPathCount(currentNode);
                predecessorList{nextNode}(end+1)=currentNode; %#ok<AGROW>
            end
        end
    end
    dependency=zeros(nodeCount,1); targetDemand=demandMatrix(sourceNode,:).';
    while stackSize>0
        downstreamNode=stack(stackSize); stackSize=stackSize-1; predecessors=predecessorList{downstreamNode};
        for jj=1:numel(predecessors)
            upstreamNode=predecessors(jj);
            dependency(upstreamNode)=dependency(upstreamNode)+(shortestPathCount(upstreamNode)/shortestPathCount(downstreamNode))*(targetDemand(downstreamNode)+dependency(downstreamNode));
        end
        if downstreamNode~=sourceNode, nodeLoad(downstreamNode)=nodeLoad(downstreamNode)+dependency(downstreamNode); end
    end
end
nodeLoad=nodeLoad/2;
end

function r=localPearson(x,y)
x=x(:); y=y(:); x=x-mean(x); y=y-mean(y); r=sum(x.*y)/sqrt(sum(x.^2)*sum(y.^2));
end

function r=localSpearman(x,y)
r=localPearson(localRanks(x),localRanks(y));
end

function ranks=localRanks(x)
[sx,ord]=sort(x(:)); ranks=zeros(size(x(:))); n=numel(sx); i=1;
while i<=n
    j=i; while j<n && sx(j+1)==sx(i), j=j+1; end
    ranks(ord(i:j))=(i+j)/2; i=j+1;
end
end

function [b,r2]=fitOLS(X,y)
b=X\y; residual=y-X*b; denom=sum((y-mean(y)).^2); r2=1-sum(residual.^2)/denom;
end

function value=localBalancedAccuracy(y,score)
keep=y~=0; truth=y(keep)>0; pred=score(keep)>0;
tpr=mean(pred(truth)); tnr=mean(~pred(~truth)); value=(tpr+tnr)/2;
end

function value=localAUC(label,score,keep)
label=label(keep); score=score(keep); ranks=localRanks(score); n1=sum(label); n0=sum(~label);
value=(sum(ranks(label))-n1*(n1+1)/2)/(n1*n0);
end

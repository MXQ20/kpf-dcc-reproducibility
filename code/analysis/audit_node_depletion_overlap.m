%% AUDIT: node-level depletion / continuation-hotspot overlap
% Read-only diagnostic for the Step19 frozen experiment.
% Primary question: does preferential removal of nodes carrying the
% cluster-vs-independent differential load explain the trigger reversal?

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
outDir = fullfile(packageDir, 'results', 'mechanism', 'depletion');
if ~isfolder(outDir), mkdir(outDir); end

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
    double(s14.rankMatchedSourceTemplates(:, :, 3)), ...
    double(s14.rankMatchedSourceTemplates(:, :, 4)));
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
RemovedSignedStress = zeros(nRow, 1);
RemovedClusterSpecificShare = zeros(nRow, 1);
RemovedIndependentSpecificShare = zeros(nRow, 1);
TopKOverlapContrast = zeros(nRow, 1);
maskMismatchCount = 0;

row = 0;
for ti = 1:nTopology
    for ri = 1:nRealization
        A = logical(s19.networkAdjacency{ti, ri});
        n = size(A, 1);
        C = double(s19.networkCapacity{ti, ri}(:));
        [R, pairSource, pairTarget] = buildRoutingInfluenceMatrixAudit(A);
        pairCount = numel(pairSource);
        forwardIndex = sub2ind([n, n], pairSource, pairTarget);
        reverseIndex = sub2ind([n, n], pairTarget, pairSource);
        groupID = double(getHighResponseAssignmentAudit( ...
            s19.targetClusterAssignments, ti, ri, mappingIndex));
        targetSignals = mapSourceSignalsAudit(sourceTemplates, ...
            sourceClusterID, sourceClusterLabels, groupID(:), ...
            snapshotIndices, snapshotPermutation);
        masks = logical(s19.naturalInitialFailureMasks{ti, ri});

        for si = 1:nSnapshot
            loads = zeros(n, 2);
            for fi = 1:2
                demandPair = buildFixedTotalDemandAudit( ...
                    targetSignals(:, si, fi), eta, pairSource, ...
                    pairTarget, pairCount);
                loads(:, fi) = R * demandPair;
            end
            ratioI = loads(:, 1) ./ max(C, eps);
            ratioC = loads(:, 2) ./ max(C, eps);
            expectedI = loads(:,1) > C + 1.0e-10 .* max(C,1);
            expectedC = loads(:,2) > C + 1.0e-10 .* max(C,1);
            maskMismatchCount = maskMismatchCount + ...
                sum(xor(expectedI, masks(:,1,si))) + ...
                sum(xor(expectedC, masks(:,2,si)));
            signedStress = ratioC - ratioI;
            clusterSpecific = max(signedStress, 0);
            independentSpecific = max(-signedStress, 0);

            for tr = 1:nTrigger
                row = row + 1;
                M = masks(:, tr, si);
                k = sum(M);
                Topology(row) = string(topologyLabels{ti});
                Realization(row) = double(s19.selectedRealizationIndices(ri));
                NetworkID(row) = Topology(row) + "_" + sprintf('%02d', Realization(row));
                SnapshotRank(row) = si;
                TriggerIndex(row) = tr;
                if tr == 1, Trigger(row) = "Independent"; else, Trigger(row) = "Cluster"; end
                InitialFailureCount(row) = k;
                OutcomeDeltaPP(row) = 100 * ( ...
                    double(s19.naturalTotalFailureCount(ti,ri,tr,3,si)) - ...
                    double(s19.naturalTotalFailureCount(ti,ri,tr,2,si))) / n;

                if k > 0
                    RemovedSignedStress(row) = mean(signedStress(M));
                    [~, orderC] = sort(ratioC, 'descend');
                    [~, orderI] = sort(ratioI, 'descend');
                    topC = false(n,1); topI = false(n,1);
                    topC(orderC(1:k)) = true;
                    topI(orderI(1:k)) = true;
                    TopKOverlapContrast(row) = ...
                        (sum(M & topC) - sum(M & topI)) / k;
                else
                    RemovedSignedStress(row) = 0;
                    TopKOverlapContrast(row) = 0;
                end
                RemovedClusterSpecificShare(row) = ...
                    sum(clusterSpecific(M)) / max(sum(clusterSpecific), eps);
                RemovedIndependentSpecificShare(row) = ...
                    sum(independentSpecific(M)) / max(sum(independentSpecific), eps);
            end
        end
    end
end

T = table(Topology, Realization, NetworkID, SnapshotRank, TriggerIndex, ...
    Trigger, InitialFailureCount, OutcomeDeltaPP, RemovedSignedStress, ...
    RemovedClusterSpecificShare, RemovedIndependentSpecificShare, ...
    TopKOverlapContrast);
writetable(T, fullfile(outDir, 'node_depletion_scenarios.csv'));

% Primary regression. Signed stress > 0 means the initial wound removes
% nodes more loaded by cluster continuation than by independent continuation.
isCluster = double(T.TriggerIndex == 2);
isWS = double(T.Topology == "WS");
isBA = double(T.Topology == "BA");
countFrac = T.InitialFailureCount / 100;
X0 = [ones(height(T),1), isCluster, countFrac, countFrac.^2, isWS, isBA];
X1 = [X0, T.RemovedSignedStress];
b0 = X0 \ T.OutcomeDeltaPP;
b1 = X1 \ T.OutcomeDeltaPP;
r20 = 1 - sum((T.OutcomeDeltaPP-X0*b0).^2) / ...
    sum((T.OutcomeDeltaPP-mean(T.OutcomeDeltaPP)).^2);
r21 = 1 - sum((T.OutcomeDeltaPP-X1*b1).^2) / ...
    sum((T.OutcomeDeltaPP-mean(T.OutcomeDeltaPP)).^2);

% Paired interaction: cluster-trigger arm minus independent-trigger arm.
I = T(T.TriggerIndex==1, :);
Ctab = T(T.TriggerIndex==2, :);
assert(all(I.NetworkID == Ctab.NetworkID) && ...
    all(I.SnapshotRank == Ctab.SnapshotRank));
pairedOutcomeGap = Ctab.OutcomeDeltaPP - I.OutcomeDeltaPP;
pairedDepletionGap = Ctab.RemovedSignedStress - I.RemovedSignedStress;
pairedTopKGap = Ctab.TopKOverlapContrast - I.TopKOverlapContrast;
Rprimary = corrcoef(pairedOutcomeGap, pairedDepletionGap);
RtopK = corrcoef(pairedOutcomeGap, pairedTopKGap);

% Network-cluster bootstrap for primary regression coefficients.
rng(20261123, 'twister');
networkIDs = unique(T.NetworkID, 'stable');
B = 2000;
boot = zeros(B, 3); % stress beta, adjusted trigger beta, paired correlation
for bi = 1:B
    sampled = networkIDs(randi(numel(networkIDs), numel(networkIDs), 1));
    Tb = T([],:);
    Ib = I([],:); Cb = Ctab([],:);
    for ni = 1:numel(sampled)
        Tb = [Tb; T(T.NetworkID==sampled(ni),:)]; %#ok<AGROW>
        Ib = [Ib; I(I.NetworkID==sampled(ni),:)]; %#ok<AGROW>
        Cb = [Cb; Ctab(Ctab.NetworkID==sampled(ni),:)]; %#ok<AGROW>
    end
    ic = double(Tb.TriggerIndex==2);
    iw = double(Tb.Topology=="WS"); iba = double(Tb.Topology=="BA");
    cf = Tb.InitialFailureCount/100;
    Xb = [ones(height(Tb),1), ic, cf, cf.^2, iw, iba, Tb.RemovedSignedStress];
    bb = Xb \ Tb.OutcomeDeltaPP;
    boot(bi,1:2) = [bb(end), bb(2)];
    go = Cb.OutcomeDeltaPP-Ib.OutcomeDeltaPP;
    gd = Cb.RemovedSignedStress-Ib.RemovedSignedStress;
    rb = corrcoef(go,gd);
    boot(bi,3) = rb(1,2);
end
ci = quantile(boot, [0.025,0.975], 1);

fid = fopen(fullfile(outDir, 'node_depletion_summary.txt'), 'w');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, 'Rows: %d; networks: %d; matched network-snapshot pairs: %d\n', ...
    height(T), numel(networkIDs), height(I));
fprintf(fid, 'Reconstructed initial-mask node mismatches: %d\n', ...
    maskMismatchCount);
fprintf(fid, 'Raw mean delta, Independent trigger: %.6f pp\n', ...
    mean(I.OutcomeDeltaPP));
fprintf(fid, 'Raw mean delta, Cluster trigger: %.6f pp\n', ...
    mean(Ctab.OutcomeDeltaPP));
fprintf(fid, 'Raw trigger interaction: %.6f pp\n', ...
    mean(pairedOutcomeGap));
fprintf(fid, 'Mean removed signed stress, Independent trigger: %.9f\n', ...
    mean(I.RemovedSignedStress));
fprintf(fid, 'Mean removed signed stress, Cluster trigger: %.9f\n', ...
    mean(Ctab.RemovedSignedStress));
fprintf(fid, 'Mean depletion gap: %.9f\n', mean(pairedDepletionGap));
fprintf(fid, 'Base adjusted trigger coefficient: %.6f pp\n', b0(2));
fprintf(fid, 'With depletion, stress coefficient: %.6f pp/unit [95%% %.6f, %.6f]\n', ...
    b1(end), ci(1,1), ci(2,1));
fprintf(fid, 'With depletion, adjusted trigger coefficient: %.6f pp [95%% %.6f, %.6f]\n', ...
    b1(2), ci(1,2), ci(2,2));
fprintf(fid, 'Trigger coefficient attenuation: %.3f %%\n', ...
    100*(1-abs(b1(2))/abs(b0(2))));
fprintf(fid, 'R2 base / with depletion: %.6f / %.6f\n', r20, r21);
fprintf(fid, 'Paired outcome-gap vs depletion-gap correlation: %.6f [95%% %.6f, %.6f]\n', ...
    Rprimary(1,2), ci(1,3), ci(2,3));
fprintf(fid, 'Paired outcome-gap vs top-k-overlap-gap correlation: %.6f\n', ...
    RtopK(1,2));

disp(fileread(fullfile(outDir, 'node_depletion_summary.txt')));

function assignment = getHighResponseAssignmentAudit(assignments, ti, ri, mi)
    if ndims(assignments) >= 4
        assignment = assignments{ti, ri, mi, 1};
    else
        assignment = assignments{ti, ri, mi};
    end
end

function targetSignals = mapSourceSignalsAudit(sourceTemplates, ...
    sourceClusterID, sourceClusterLabels, targetGroupID, ...
    snapshotIndices, snapshotPermutation)
    [n,~,signalCount] = size(sourceTemplates);
    nSnapshot = numel(snapshotIndices);
    clusterCount = numel(sourceClusterLabels);
    targetSignals = zeros(n,nSnapshot,signalCount);
    for si = 1:nSnapshot
        for tg = 1:clusterCount
            sc = snapshotPermutation(si,tg);
            sourceNodes = find(sourceClusterID==sourceClusterLabels(sc));
            targetNodes = find(targetGroupID==tg);
            for sig = 1:signalCount
                targetSignals(targetNodes,si,sig) = ...
                    sourceTemplates(sourceNodes,snapshotIndices(si),sig);
            end
        end
    end
end

function pairVector = buildFixedTotalDemandAudit(nodeSignal, eta, ...
    pairSource, pairTarget, pairCount)
    m = 1 + eta*nodeSignal(:);
    pairVector = m(pairSource).*m(pairTarget);
    pairVector = pairVector*(pairCount/sum(pairVector));
end

function [R,pairSource,pairTarget] = buildRoutingInfluenceMatrixAudit(A)
    n = size(A,1); pairCount=n*(n-1)/2;
    pairSource=zeros(pairCount,1); pairTarget=zeros(pairCount,1); p=0;
    for s=1:n-1
        for t=s+1:n
            p=p+1; pairSource(p)=s; pairTarget(p)=t;
        end
    end
    nbr=cell(n,1);
    for i=1:n, nbr{i}=find(A(i,:)); end
    dist=inf(n); paths=zeros(n);
    for s=1:n
        d=-ones(n,1); pc=zeros(n,1); d(s)=0; pc(s)=1;
        q=zeros(n,1); h=1; tail=1; q(1)=s;
        while h<=tail
            v=q(h); h=h+1;
            for w=nbr{v}
                if d(w)<0, d(w)=d(v)+1; tail=tail+1; q(tail)=w; end
                if d(w)==d(v)+1, pc(w)=pc(w)+pc(v); end
            end
        end
        dist(s,:)=d; paths(s,:)=pc;
    end
    R=zeros(n,pairCount);
    for j=1:pairCount
        s=pairSource(j); t=pairTarget(j); D=dist(s,t); denom=paths(s,t);
        for v=1:n
            if v~=s && v~=t && dist(s,v)+dist(v,t)==D
                R(v,j)=paths(s,v)*paths(v,t)/denom;
            end
        end
    end
end

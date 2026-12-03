function summary = henon_step24at_structural_smoke()
% Predetermined R02 ER/WS/BA fixtures, all 7 variants, strict information audit.
scriptDirectory=fileparts(mfilename('fullpath'));
outputDirectory=fullfile(scriptDirectory,'output');
if ~isfolder(outputDirectory),mkdir(outputDirectory);end
results=cell(7,1);
for variantIndex=0:6
    fprintf('SMOKE variant %d of 6\n',variantIndex);
    results{variantIndex+1}=henon_step24at_structural_driver(2,variantIndex,'smoke');
    assert(results{variantIndex+1}.SoftwarePass && results{variantIndex+1}.ScenarioCount==3);
end
summary=struct('Protocol','henon-step24at-structural-ablation-v1', ...
    'Mode','smoke','SoftwarePass',all(cellfun(@(s)s.SoftwarePass,results)), ...
    'VariantCount',7,'ScenarioCount',21,'FixtureCount',3, ...
    'FullExactPass',results{1}.FullExactPass,'FullArchivePass',results{1}.FullArchivePass, ...
    'InformationCheckPass',all(cellfun(@(s)s.InformationCheckPass,results)), ...
    'InformationCheckCount',sum(cellfun(@(s)s.InformationCheckCount,results)), ...
    'CoreSHA256',results{1}.CoreSHA256,'Variants',{results});
assert(summary.SoftwarePass && summary.FullExactPass && summary.FullArchivePass && ...
    summary.InformationCheckPass && summary.InformationCheckCount==7);
save(fullfile(outputDirectory,'smoke_results.mat'),'results','summary','-v7.3');
path=fullfile(outputDirectory,'smoke_summary.json');
fid=fopen([path '.partial'],'w');assert(fid>=0);
cleanup=onCleanup(@()fclose(fid));
fprintf(fid,'%s\n',jsonencode(summary,PrettyPrint=true));clear cleanup;
movefile([path '.partial'],path,'f');
fprintf('STRUCTURAL SMOKE PASS: 21 fixture-variant runs, 7 information checks.\n');
end

function report = RUN_SMOKE_TEST()
%RUN_SMOKE_TEST Check the released files without rerunning long experiments.

packageRoot = fileparts(mfilename('fullpath'));
analysisDirectory = fullfile(packageRoot, 'code', 'analysis');
controllerDirectory = fullfile(packageRoot, 'code', 'controller');
cascadeDirectory = fullfile(packageRoot, 'code', 'cascade');
baselineDirectory = fullfile(packageRoot, 'code', 'baselines');
addpath(analysisDirectory, controllerDirectory, cascadeDirectory, ...
    baselineDirectory);

requiredFiles = {
    fullfile('data', 'inputs', 'Step14_OD_demand_injection_and_routing_response.mat')
    fullfile('data', 'inputs', 'Step18_five_signal_source_ablation_cascade.mat')
    fullfile('data', 'inputs', 'Step19_multinode_trigger_postforcing_causal_test.mat')
    fullfile('data', 'inputs', 'henon_blind_networks_r11_r12.mat')
    fullfile('data', 'inputs', 'henon_continuation_ensemble_holdout_synthetic_h01_h06.mat')
    fullfile('code', 'controller', 'henon_step24at_current_od_core.m')
    fullfile('code', 'controller', 'henon_step24at_ensemble_guard_core.m')
    fullfile('results', 'topology', 'aggregate_summary.json')
    fullfile('results', 'dynamic_od', 'sequential_measured_od_statistics.json')
    };
for fileIndex = 1:numel(requiredFiles)
    assert(isfile(fullfile(packageRoot, requiredFiles{fileIndex})), ...
        'Missing released file: %s', requiredFiles{fileIndex});
end

csvChecks = {
    fullfile('results', 'heldout', 'r11_scenario_results.csv'), 42
    fullfile('results', 'heldout', 'r12_scenario_results.csv'), 42
    fullfile('results', 'topology', 'scenario_results_all.csv'), 420
    fullfile('results', 'k7', 'all_scenarios.csv'), 252
    fullfile('results', 'static_od', 'scenario_results.csv'), 28
    fullfile('results', 'dynamic_od', 'abilene', 'scenario_results.csv'), 48
    fullfile('results', 'dynamic_od', 'geant', 'scenario_results.csv'), 48
    fullfile('results', 'mechanism', 'depletion', 'node_depletion_scenarios.csv'), 4320
    fullfile('results', 'mechanism', 'route_pressure', 'remaining_route_pressure_scenarios.csv'), 4320
    };
for checkIndex = 1:size(csvChecks, 1)
    relativePath = csvChecks{checkIndex, 1};
    expectedRows = csvChecks{checkIndex, 2};
    tableValue = readtable(fullfile(packageRoot, relativePath), ...
        'TextType', 'string');
    assert(height(tableValue) == expectedRows, ...
        '%s contains %d rows; expected %d.', relativePath, ...
        height(tableValue), expectedRows);
end

jsondecode(fileread(fullfile(packageRoot, 'results', 'topology', ...
    'aggregate_summary.json')));
jsondecode(fileread(fullfile(packageRoot, 'results', 'dynamic_od', ...
    'sequential_measured_od_statistics.json')));

paper = recompute_paper_summaries(packageRoot);
assert(paper.Blind.ScenarioCount == 84);
assert(paper.Transfer.NetworkCount == 30 && ...
    paper.Transfer.ScenarioCount == 420);
assert(paper.Transfer.AnyStrictNegativeCount == 19);

report = struct();
report.Status = 'PASS';
report.CheckedFiles = numel(requiredFiles);
report.CheckedTables = size(csvChecks, 1);
report.BlindScenarioCount = paper.Blind.ScenarioCount;
report.TransferScenarioCount = paper.Transfer.ScenarioCount;
report.TransferAdverseCount = paper.Transfer.AnyStrictNegativeCount;
report.RunDate = char(datetime('today', 'Format', 'yyyy-MM-dd'));
report.MATLABRelease = version('-release');
reportFile = fullfile(packageRoot, 'tests', 'MATLAB_SMOKE_REPORT.json');
fid = fopen(reportFile, 'w');
assert(fid >= 0, 'Could not write the MATLAB smoke-test report.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, '%s\n', jsonencode(report, PrettyPrint=true));
clear cleanup;
fprintf('Release smoke test: PASS (%d files, %d tables).\n', ...
    report.CheckedFiles, report.CheckedTables);
end

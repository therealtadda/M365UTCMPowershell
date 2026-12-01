Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

Describe 'TCM capacity estimates' {
    It 'Does not invent tenant usage when counts are omitted' {
        $result = Get-UTCMCapacityEstimate
        $result.Estimate.EvaluationsPerDay | Should -BeNullOrEmpty
        $result.Estimate.BasicSnapshotJobSlotsRemaining | Should -BeNullOrEmpty
        $result.Estimate.ProjectedMonthlyExtractions | Should -BeNullOrEmpty
        $result.CleanupGuidance | Should -Match 'Remove-UTCMSnapshot'
    }

    It 'Calculates evaluations, available basic job slots and planned extractions' {
        $result = Get-UTCMCapacityEstimate -MonitorResourceCount 20,30 -ExistingSnapshotJobCount 11 `
            -ExtractedThisMonth 1000 -PlannedExtractionCount 200
        $result.Estimate.MonitorResourceInstances | Should -Be 50
        $result.Estimate.EvaluationsPerDay | Should -Be 200
        $result.Estimate.BasicSnapshotJobSlotsRemaining | Should -Be 1
        $result.Estimate.ProjectedMonthlyExtractions | Should -Be 1200
    }

    It 'Clamps remaining job slots at zero without assuming an increased licensed quota' {
        (Get-UTCMCapacityEstimate -ExistingSnapshotJobCount 15).Estimate.BasicSnapshotJobSlotsRemaining | Should -Be 0
    }
}

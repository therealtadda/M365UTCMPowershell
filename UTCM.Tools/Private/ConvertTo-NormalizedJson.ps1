function ConvertTo-NormalizedJson {
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowNull()][AllowEmptyString()][AllowEmptyCollection()]$InputObject)

    function ConvertTo-UTCMCanonicalValue {
        param([AllowNull()]$Value)

        if ($null -eq $Value) { return $null }

        if ($Value -is [System.Collections.IDictionary] -or $Value -is [pscustomobject]) {
            $isDictionary = $Value -is [System.Collections.IDictionary]
            [string[]]$names = @(
                if ($isDictionary) {
                    $Value.Keys | ForEach-Object { [string]$_ }
                } else {
                    $Value.PSObject.Properties.Name
                }
            )
            [Array]::Sort($names, [StringComparer]::Ordinal)
            $result = [System.Collections.Specialized.OrderedDictionary]::new([StringComparer]::Ordinal)
            foreach ($name in $names) {
                $propertyValue = if ($isDictionary) { $Value[$name] } else { $Value.PSObject.Properties[$name].Value }
                $result.Add($name, (ConvertTo-UTCMCanonicalValue -Value $propertyValue))
            }
            return ,$result
        }

        if ($Value -is [System.Collections.IEnumerable] -and $Value -isnot [string]) {
            $items = [System.Collections.Generic.List[object]]::new()
            foreach ($item in $Value) {
                $items.Add((ConvertTo-UTCMCanonicalValue -Value $item))
            }
            return ,$items.ToArray()
        }

        return $Value
    }

    $canonical = ConvertTo-UTCMCanonicalValue -Value $InputObject
    return (ConvertTo-Json -InputObject $canonical -Depth 99 -Compress)
}
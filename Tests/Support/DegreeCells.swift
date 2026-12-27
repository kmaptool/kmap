@testable import kmap

/// By name, `N44E033`.
func cells(_ names: String...) -> [DegreeCell] { names.compactMap { DegreeCell(name: $0) } }

func cell(_ lat: Int, _ lon: Int) -> DegreeCell { DegreeCell(lat: lat, lon: lon) }

"""
F1 Race Prediction Project - Module 1: Data Validation & Quality Assurance
Validates FastF1 collected data (2018-2025) in YOUR actual structure
"""

import pandas as pd
import numpy as np
from pathlib import Path
from datetime import datetime
import json

class F1DataValidator:
    """Validates collected F1 race data for quality and completeness"""
    
    def __init__(self, data_dir='data/raw/fastf1'):
        self.data_dir = Path(data_dir)
        self.report = {
            'timestamp': datetime.now().isoformat(),
            'coverage': {},
            'quality': {},
            'issues': [],
            'recommendations': []
        }
        
    def validate_all(self):
        """Run complete validation suite"""
        print("=" * 80)
        print("F1 DATA VALIDATION - MODULE 1")
        print("=" * 80)
        
        # 1. Coverage Check
        print("\n[1/5] Checking Data Coverage...")
        self.check_coverage()
        
        # 2. Data Integrity
        print("\n[2/5] Validating Data Integrity...")
        self.check_integrity()
        
        # 3. File Completeness
        print("\n[3/5] Checking File Completeness per Race...")
        self.check_file_completeness()
        
        # 4. Missing Data Analysis
        print("\n[4/5] Analyzing Missing Data Patterns...")
        self.analyze_missing_data()
        
        # 5. Generate Report
        print("\n[5/5] Generating Quality Report...")
        self.generate_report()
        
        print("\n" + "=" * 80)
        print("VALIDATION COMPLETE")
        print("=" * 80)
        
    def check_coverage(self):
        """Check if we have all expected races and sessions"""
        
        # Expected races per year
        expected_races = {
            2018: 21, 2019: 21, 2020: 17,  # COVID reduced
            2021: 22, 2022: 22, 2023: 22, 2024: 24,
            2025: 18  # Partial season
        }
        
        coverage = {}
        total_races_found = 0
        total_races_expected = 0
        
        for year in range(2018, 2026):
            year_path = self.data_dir / str(year)
            
            if not year_path.exists():
                coverage[year] = {
                    'races_found': 0,
                    'races_expected': expected_races.get(year, 0),
                    'percentage': 0,
                    'status': '✗'
                }
                self.report['issues'].append(f"MISSING: Year {year} folder not found")
                total_races_expected += expected_races.get(year, 0)
                continue
            
            # Count race folders (round_XX_*)
            race_folders = [d for d in year_path.iterdir() 
                          if d.is_dir() and d.name.startswith('round_')]
            races_found = len(race_folders)
            races_expected = expected_races.get(year, 21)
            
            percentage = round((races_found / races_expected) * 100, 1) if races_expected > 0 else 0
            
            if percentage >= 95:
                status = '✓'
            elif percentage >= 80:
                status = '⚠'
            else:
                status = '✗'
            
            coverage[year] = {
                'races_found': races_found,
                'races_expected': races_expected,
                'percentage': percentage,
                'status': status
            }
            
            total_races_found += races_found
            total_races_expected += races_expected
            
            if races_found < races_expected:
                self.report['issues'].append(
                    f"{year}: Missing {races_expected - races_found} races "
                    f"({races_found}/{races_expected})"
                )
        
        self.report['coverage'] = coverage
        self.report['total_races_found'] = total_races_found
        self.report['total_races_expected'] = total_races_expected
        
        # Print summary
        overall_pct = (total_races_found / total_races_expected * 100) if total_races_expected > 0 else 0
        print(f"   Total Races: {total_races_found}/{total_races_expected} ({overall_pct:.1f}%)")
        print()
        for year, data in coverage.items():
            print(f"   {data['status']} {year}: {data['races_found']}/{data['races_expected']} "
                  f"({data['percentage']}%)")
    
    def check_integrity(self):
        """Validate data integrity for lap times, positions, weather"""
        
        print("   Sampling races to validate data quality...")
        
        integrity_stats = {
            'races_checked': 0,
            'valid_lap_times_pct': 0,
            'complete_sectors_pct': 0,
            'valid_positions_pct': 0,
            'valid_weather_pct': 0,
            'issues_found': []
        }
        
        sample_races = []
        
        # Sample 3 races per year for validation
        for year in range(2018, 2026):
            year_path = self.data_dir / str(year)
            if not year_path.exists():
                continue
            
            race_folders = sorted([d for d in year_path.iterdir() 
                                 if d.is_dir() and d.name.startswith('round_')])
            
            # Sample first, middle, last race
            if len(race_folders) >= 3:
                sample_races.extend([race_folders[0], 
                                   race_folders[len(race_folders)//2], 
                                   race_folders[-1]])
            else:
                sample_races.extend(race_folders)
        
        valid_laps = 0
        total_laps = 0
        valid_weather = 0
        total_weather = 0
        
        for race_path in sample_races[:20]:  # Check max 20 races for speed
            try:
                # Check laps.parquet
                laps_file = race_path / 'laps.parquet'
                if laps_file.exists():
                    df_laps = pd.read_parquet(laps_file)
                    total_laps += len(df_laps)
                    
                    # Validate lap times (should be timedelta or seconds, between 60-180s)
                    if 'LapTime' in df_laps.columns:
                        # Convert to seconds if timedelta
                        lap_times = pd.to_timedelta(df_laps['LapTime']).dt.total_seconds()
                        valid_laps += ((lap_times >= 60) & (lap_times <= 180)).sum()
                
                # Check weather.parquet
                weather_file = race_path / 'weather.parquet'
                if weather_file.exists():
                    df_weather = pd.read_parquet(weather_file)
                    total_weather += len(df_weather)
                    
                    # Basic weather validation
                    if 'AirTemp' in df_weather.columns:
                        air_temp = df_weather['AirTemp']
                        valid_weather += ((air_temp >= 0) & (air_temp <= 50)).sum()
                
                integrity_stats['races_checked'] += 1
                
            except Exception as e:
                integrity_stats['issues_found'].append(
                    f"Error reading {race_path.name}: {str(e)}"
                )
        
        if total_laps > 0:
            integrity_stats['valid_lap_times_pct'] = round(valid_laps / total_laps * 100, 1)
        if total_weather > 0:
            integrity_stats['valid_weather_pct'] = round(valid_weather / total_weather * 100, 1)
        
        self.report['quality'] = integrity_stats
        
        print(f"   ✓ Checked {integrity_stats['races_checked']} sample races")
        print(f"   ✓ Valid lap times: {integrity_stats['valid_lap_times_pct']}%")
        print(f"   ✓ Valid weather: {integrity_stats['valid_weather_pct']}%")
    
    def check_file_completeness(self):
        """Check if each race has all required files"""
        
        required_files = ['results.parquet', 'laps.parquet', 'weather.parquet']
        optional_files = ['pit_stops.parquet', 'race_control.parquet']
        
        completeness_stats = {
            'races_with_all_required': 0,
            'races_with_all_optional': 0,
            'total_races_checked': 0,
            'missing_files': []
        }
        
        for year in range(2018, 2026):
            year_path = self.data_dir / str(year)
            if not year_path.exists():
                continue
            
            race_folders = [d for d in year_path.iterdir() 
                          if d.is_dir() and d.name.startswith('round_')]
            
            for race_path in race_folders:
                completeness_stats['total_races_checked'] += 1
                
                # Check required files
                required_present = all((race_path / f).exists() for f in required_files)
                if required_present:
                    completeness_stats['races_with_all_required'] += 1
                else:
                    missing = [f for f in required_files if not (race_path / f).exists()]
                    completeness_stats['missing_files'].append({
                        'race': f"{year}/{race_path.name}",
                        'missing': missing
                    })
                
                # Check optional files
                optional_present = all((race_path / f).exists() for f in optional_files)
                if optional_present:
                    completeness_stats['races_with_all_optional'] += 1
        
        self.report['completeness'] = completeness_stats
        
        total = completeness_stats['total_races_checked']
        required = completeness_stats['races_with_all_required']
        optional = completeness_stats['races_with_all_optional']
        
        print(f"   Total races checked: {total}")
        print(f"   ✓ All required files: {required}/{total} ({required/total*100:.1f}%)")
        print(f"   ✓ All optional files: {optional}/{total} ({optional/total*100:.1f}%)")
        
        if completeness_stats['missing_files']:
            print(f"   ⚠ {len(completeness_stats['missing_files'])} races with missing files")
    
    def analyze_missing_data(self):
        """Analyze patterns in missing data"""
        
        missing_patterns = {
            'years_with_issues': [],
            'circuits_with_issues': [],
            'file_types_missing': {}
        }
        
        for year in range(2018, 2026):
            year_path = self.data_dir / str(year)
            if not year_path.exists():
                missing_patterns['years_with_issues'].append(year)
                continue
            
            race_folders = [d for d in year_path.iterdir() 
                          if d.is_dir() and d.name.startswith('round_')]
            
            if len(race_folders) == 0:
                missing_patterns['years_with_issues'].append(year)
        
        self.report['missing_patterns'] = missing_patterns
        
        if missing_patterns['years_with_issues']:
            print(f"   ⚠ Years with data issues: {missing_patterns['years_with_issues']}")
        else:
            print("   ✓ No systematic missing data patterns detected")
    
    def generate_report(self):
        """Generate comprehensive quality report"""
        
        report_path = Path('data/reports/data_quality_report.json')
        report_path.parent.mkdir(parents=True, exist_ok=True)
        
        total_races = self.report.get('total_races_found', 0)
        expected_races = self.report.get('total_races_expected', 0)
        coverage_score = (total_races / expected_races * 100) if expected_races > 0 else 0
        
        summary = f"""
╔══════════════════════════════════════════════════════════════════════════════╗
║                        F1 DATA QUALITY REPORT                                ║
║                        {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}                              ║
╚══════════════════════════════════════════════════════════════════════════════╝

COVERAGE SUMMARY
────────────────────────────────────────────────────────────────────────────────
Total Races Collected: {total_races} / {expected_races} ({coverage_score:.1f}%)

By Year:
"""
        
        for year, data in self.report['coverage'].items():
            summary += f"  {data['status']} {year}: {data['races_found']}/{data['races_expected']} races ({data['percentage']}%)\n"
        
        quality = self.report.get('quality', {})
        completeness = self.report.get('completeness', {})
        
        summary += f"""
DATA QUALITY METRICS
────────────────────────────────────────────────────────────────────────────────
Races Sampled: {quality.get('races_checked', 0)}
Valid Lap Times: {quality.get('valid_lap_times_pct', 0)}%
Valid Weather Data: {quality.get('valid_weather_pct', 0)}%

FILE COMPLETENESS
────────────────────────────────────────────────────────────────────────────────
Races with All Required Files: {completeness.get('races_with_all_required', 0)}/{completeness.get('total_races_checked', 0)}
Races with All Optional Files: {completeness.get('races_with_all_optional', 0)}/{completeness.get('total_races_checked', 0)}

ISSUES IDENTIFIED: {len(self.report['issues'])}
────────────────────────────────────────────────────────────────────────────────
"""
        
        for i, issue in enumerate(self.report['issues'][:10], 1):
            summary += f"  {i}. {issue}\n"
        
        if len(self.report['issues']) > 10:
            summary += f"  ... and {len(self.report['issues']) - 10} more issues\n"
        
        # Overall assessment
        if coverage_score >= 95 and quality.get('valid_lap_times_pct', 0) >= 95:
            status = "✓ EXCELLENT - Ready for feature engineering"
        elif coverage_score >= 85 and quality.get('valid_lap_times_pct', 0) >= 90:
            status = "⚠ GOOD - Minor cleanup recommended"
        else:
            status = "✗ NEEDS WORK - Address issues before proceeding"
        
        summary += f"""
OVERALL ASSESSMENT
────────────────────────────────────────────────────────────────────────────────
{status}

NEXT STEPS
────────────────────────────────────────────────────────────────────────────────
→ Review missing races and re-collect if needed
→ Proceed to Module 1B: Data Cleaning & Standardization
→ Then Module 2: Feature Engineering
"""
        
        print(summary)
        
        # Save JSON report
        with open(report_path, 'w') as f:
            json.dump(self.report, f, indent=2)
        
        print(f"\n✓ Detailed report saved to: {report_path}")
        print(f"✓ Total driver-race examples: ~{total_races * 20} (assuming 20 drivers/race)")


if __name__ == "__main__":
    """
    Run validation on your collected FastF1 data
    
    Usage:
        python scripts/validate_data.py
    
    Your data structure:
        data/raw/fastf1/
        ├── 2018/
        │   └── round_01_Bahrain_Grand_Prix/
        │       ├── results.parquet
        │       ├── laps.parquet
        │       ├── weather.parquet
        │       ├── pit_stops.parquet
        │       └── race_control.parquet
    """
    
    validator = F1DataValidator(data_dir='data/raw/fastf1')
    validator.validate_all()
    
    print("\n" + "=" * 80)
    print("MODULE 1A: DATA VALIDATION COMPLETE")
    print("Next: Module 1B - Data Cleaning & Standardization")
    print("=" * 80)
"""
F1 Data Discovery Script
Scans all raw data to find unique drivers, teams, circuits, and data structures
"""

import pandas as pd
from pathlib import Path
from collections import defaultdict
import json

class F1DataDiscovery:
    """Discovers all unique values in raw F1 data"""
    
    def __init__(self, data_dir='data/raw/fastf1'):
        self.data_dir = Path(data_dir)
        
        self.unique_drivers = set()
        self.unique_teams = set()
        self.unique_circuits = set()
        self.driver_year_map = defaultdict(set)
        self.team_year_map = defaultdict(set)
        self.sample_columns = defaultdict(set)
        
    def discover_all(self):
        """Scan all data and discover unique values"""
        print("=" * 80)
        print("F1 DATA DISCOVERY - Scanning all raw data...")
        print("=" * 80)
        
        races_scanned = 0
        
        for year in range(2018, 2026):
            year_path = self.data_dir / str(year)
            if not year_path.exists():
                continue
            
            print(f"\nScanning {year}...")
            
            race_folders = sorted([d for d in year_path.iterdir() 
                                 if d.is_dir() and d.name.startswith('round_')])
            
            for race_path in race_folders:
                self._scan_race(year, race_path)
                races_scanned += 1
            
            print(f"   ✓ Scanned {len(race_folders)} races")
        
        print(f"\n{'=' * 80}")
        print(f"DISCOVERY COMPLETE - Scanned {races_scanned} races")
        print(f"{'=' * 80}")
        
        self._print_results()
        self._save_results()
    
    def _scan_race(self, year, race_path):
        """Scan a single race folder"""
        
        # Extract circuit name from folder
        circuit = race_path.name
        self.unique_circuits.add(circuit)
        
        # Scan results.parquet
        results_file = race_path / 'results.parquet'
        if results_file.exists():
            try:
                df = pd.read_parquet(results_file)
                self.sample_columns['results'].update(df.columns.tolist())
                
                # Get drivers from Abbreviation column
                if 'Abbreviation' in df.columns:
                    drivers = df['Abbreviation'].dropna().unique()
                    for driver in drivers:
                        driver_str = str(driver).strip()
                        self.unique_drivers.add(driver_str)
                        self.driver_year_map[driver_str].add(year)
                
                # Get teams from TeamName column
                if 'TeamName' in df.columns:
                    teams = df['TeamName'].dropna().unique()
                    for team in teams:
                        team_str = str(team).strip()
                        self.unique_teams.add(team_str)
                        self.team_year_map[team_str].add(year)
                        
            except Exception as e:
                print(f"   ⚠ Error reading {results_file.name}: {e}")
        
        # Scan laps.parquet
        laps_file = race_path / 'laps.parquet'
        if laps_file.exists():
            try:
                df = pd.read_parquet(laps_file)
                self.sample_columns['laps'].update(df.columns.tolist())
                
                # Get drivers from Driver column
                if 'Driver' in df.columns:
                    drivers = df['Driver'].dropna().unique()
                    for driver in drivers:
                        driver_str = str(driver).strip()
                        self.unique_drivers.add(driver_str)
                        self.driver_year_map[driver_str].add(year)
                
                # Get teams from Team column
                if 'Team' in df.columns:
                    teams = df['Team'].dropna().unique()
                    for team in teams:
                        team_str = str(team).strip()
                        self.unique_teams.add(team_str)
                        self.team_year_map[team_str].add(year)
                        
            except Exception as e:
                print(f"   ⚠ Error reading {laps_file.name}: {e}")
        
        # Scan weather.parquet
        weather_file = race_path / 'weather.parquet'
        if weather_file.exists():
            try:
                df = pd.read_parquet(weather_file)
                self.sample_columns['weather'].update(df.columns.tolist())
            except Exception as e:
                print(f"   ⚠ Error reading {weather_file.name}: {e}")
        
        # Scan pit_stops.parquet
        pit_file = race_path / 'pit_stops.parquet'
        if pit_file.exists():
            try:
                df = pd.read_parquet(pit_file)
                self.sample_columns['pit_stops'].update(df.columns.tolist())
            except Exception as e:
                print(f"   ⚠ Error reading {pit_file.name}: {e}")
    
    def _print_results(self):
        """Print discovery results"""
        
        print("\n" + "=" * 80)
        print("DISCOVERY RESULTS")
        print("=" * 80)
        
        # Drivers
        print(f"\nUNIQUE DRIVERS FOUND: {len(self.unique_drivers)}")
        print("-" * 80)
        driver_list = sorted(list(self.unique_drivers))
        for i, driver in enumerate(driver_list, 1):
            years = sorted(list(self.driver_year_map[driver]))
            year_range = f"{min(years)}-{max(years)}" if len(years) > 1 else str(years[0])
            print(f"{i:3d}. {driver:10s} (years: {year_range})")
        
        # Teams
        print(f"\nUNIQUE TEAMS FOUND: {len(self.unique_teams)}")
        print("-" * 80)
        team_list = sorted(list(self.unique_teams))
        for i, team in enumerate(team_list, 1):
            years = sorted(list(self.team_year_map[team]))
            year_range = f"{min(years)}-{max(years)}" if len(years) > 1 else str(years[0])
            print(f"{i:2d}. {team:45s} (years: {year_range})")
        
        # Circuits
        print(f"\nUNIQUE CIRCUITS FOUND: {len(self.unique_circuits)}")
        print("-" * 80)
        for i, circuit in enumerate(sorted(list(self.unique_circuits)), 1):
            print(f"{i:2d}. {circuit}")
        
        # Column structures
        print(f"\nDATA STRUCTURES (Column Names)")
        print("-" * 80)
        for file_type in sorted(self.sample_columns.keys()):
            columns = self.sample_columns[file_type]
            print(f"\n{file_type}.parquet columns ({len(columns)}):")
            for col in sorted(columns):
                print(f"   - {col}")
    
    def _save_results(self):
        """Save discovery results to JSON"""
        
        output = {
            'timestamp': pd.Timestamp.now().isoformat(),
            'summary': {
                'total_drivers': len(self.unique_drivers),
                'total_teams': len(self.unique_teams),
                'total_circuits': len(self.unique_circuits)
            },
            'drivers': {
                'list': sorted(list(self.unique_drivers)),
                'by_year': {driver: sorted(list(years)) 
                           for driver, years in sorted(self.driver_year_map.items())}
            },
            'teams': {
                'list': sorted(list(self.unique_teams)),
                'by_year': {team: sorted(list(years)) 
                           for team, years in sorted(self.team_year_map.items())}
            },
            'circuits': {
                'list': sorted(list(self.unique_circuits))
            },
            'data_structures': {
                file_type: sorted(list(columns)) 
                for file_type, columns in sorted(self.sample_columns.items())
            }
        }
        
        output_path = Path('data/reports/data_discovery.json')
        output_path.parent.mkdir(parents=True, exist_ok=True)
        
        with open(output_path, 'w') as f:
            json.dump(output, f, indent=2)
        
        print(f"\n{'=' * 80}")
        print(f"✓ Discovery results saved to: {output_path}")
        print(f"{'=' * 80}")
        
        print("\nNEXT STEPS:")
        print("1. Review the discovery results above")
        print("2. Check data/reports/data_discovery.json for full details")
        print("3. Use these results to build the proper cleaning script")
        print("4. Identify any team name variations that need standardization")


if __name__ == "__main__":
    """
    Discover all unique drivers, teams, circuits in raw data
    
    Usage:
        python scripts/discover_data.py
    
    Output:
        - Console output with all discoveries
        - data/reports/data_discovery.json with full details
    """
    
    discoverer = F1DataDiscovery(data_dir='data/raw/fastf1')
    discoverer.discover_all()
    
    print("\n" + "=" * 80)
    print("DISCOVERY COMPLETE")
    print("Ready to build cleaning script based on actual data")
    print("=" * 80)
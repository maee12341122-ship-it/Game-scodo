import 'engine_contract.dart';
class BattleshipsCell {const BattleshipsCell(this.row,this.column);final int row,column;@override bool operator==(Object o)=>o is BattleshipsCell&&o.row==row&&o.column==column;@override int get hashCode=>Object.hash(row,column);}
class BattleshipsPlacement {const BattleshipsPlacement({required this.shipIndex,required this.start,required this.horizontal});final int shipIndex;final BattleshipsCell start;final bool horizontal;List<BattleshipsCell> cells(int len)=>[for(var i=0;i<len;i++)BattleshipsCell(start.row+(horizontal?0:i),start.column+(horizontal?i:0))];}
class BattleshipsPuzzle {
  BattleshipsPuzzle({required this.width,required this.height,required List<int> fleet,required List<int> rowCounts,required List<int> columnCounts})
      :fleet=List.unmodifiable(fleet),rowCounts=List.unmodifiable(rowCounts),columnCounts=List.unmodifiable(columnCounts){
    if(width<1||height<1||this.fleet.isEmpty||this.fleet.any((n)=>n<1||n>4)||this.rowCounts.length!=height||this.columnCounts.length!=width||this.rowCounts.any((n)=>n<0||n>width)||this.columnCounts.any((n)=>n<0||n>height))throw ArgumentError('Invalid Battleships puzzle');
    final total=this.fleet.fold<int>(0,(a,b)=>a+b);if(total!=this.rowCounts.fold<int>(0,(a,b)=>a+b)||total!=this.columnCounts.fold<int>(0,(a,b)=>a+b))throw ArgumentError('Fleet totals mismatch');
  }
  final int width,height;final List<int> fleet,rowCounts,columnCounts;
}
class BattleshipsSession {BattleshipsSession({required this.puzzle});final BattleshipsPuzzle puzzle;final Map<int,BattleshipsPlacement> placements={};int moves=0;}
class BattleshipsMove {const BattleshipsMove({required this.shipIndex,required this.row,required this.column,required this.horizontal});final int shipIndex,row,column;final bool horizontal;}
class BattleshipsSnapshot {const BattleshipsSnapshot({required this.puzzle,required this.placements,required this.moves});final BattleshipsPuzzle puzzle;final Map<int,BattleshipsPlacement> placements;final int moves;}
class BattleshipsResult {const BattleshipsResult({required this.completed,required this.moves});final bool completed;final int moves;}
class BattleshipsEngine implements StatefulGameEngine<BattleshipsSession,BattleshipsPuzzle,BattleshipsMove,BattleshipsSnapshot,BattleshipsResult>{
  @override String get gameId=>'battleships';@override Future<void> initialize() async {}
  @override BattleshipsSession createSession(BattleshipsPuzzle p)=>BattleshipsSession(puzzle:p);
  Set<BattleshipsCell> _occupied(BattleshipsSession s){final set=<BattleshipsCell>{};for(final e in s.placements.entries){set.addAll(e.value.cells(s.puzzle.fleet[e.key]));}return set;}
  bool _valid(BattleshipsSession s,BattleshipsPlacement p){final q=s.puzzle;if(p.shipIndex<0||p.shipIndex>=q.fleet.length||s.placements.containsKey(p.shipIndex))return false;final cells=p.cells(q.fleet[p.shipIndex]);if(cells.any((c)=>c.row<0||c.row>=q.height||c.column<0||c.column>=q.width))return false;final occupied=_occupied(s);for(final c in cells){for(var dr=-1;dr<=1;dr++){for(var dc=-1;dc<=1;dc++){if(occupied.contains(BattleshipsCell(c.row+dr,c.column+dc)))return false;}}}return true;}
  @override MoveOutcome<BattleshipsSession> applyMove(BattleshipsSession s,BattleshipsMove m){final p=BattleshipsPlacement(shipIndex:m.shipIndex,start:BattleshipsCell(m.row,m.column),horizontal:m.horizontal);if(!_valid(s,p))return MoveOutcome(accepted:false,session:s,message:'invalid_or_touching_ship');s.placements[m.shipIndex]=p;s.moves++;return MoveOutcome(accepted:true,session:s);}
  @override ValidationOutcome validate(BattleshipsSession s){if(s.placements.length!=s.puzzle.fleet.length)return const ValidationOutcome(isValid:true,isComplete:false,message:'fleet_incomplete');final rows=List<int>.filled(s.puzzle.height,0),cols=List<int>.filled(s.puzzle.width,0);for(final e in s.placements.entries){for(final c in e.value.cells(s.puzzle.fleet[e.key])){rows[c.row]++;cols[c.column]++;}}for(var i=0;i<rows.length;i++){if(rows[i]!=s.puzzle.rowCounts[i])return const ValidationOutcome(isValid:false,isComplete:false,message:'row_mismatch');}for(var i=0;i<cols.length;i++){if(cols[i]!=s.puzzle.columnCounts[i])return const ValidationOutcome(isValid:false,isComplete:false,message:'column_mismatch');}return const ValidationOutcome(isValid:true,isComplete:true,message:'solved');}
  @override HintOutcome generateHint(BattleshipsSession s,HintLevel l){for(var i=0;i<s.puzzle.fleet.length;i++){if(!s.placements.containsKey(i))return HintOutcome(available:true,message:'consider_ship_length',value:s.puzzle.fleet[i]);}return const HintOutcome(available:false,message:'no_hint_available');}
  @override BattleshipsSnapshot saveSession(BattleshipsSession s)=>BattleshipsSnapshot(puzzle:s.puzzle,placements:Map.unmodifiable(s.placements),moves:s.moves);
  @override BattleshipsSession restoreSession(BattleshipsSnapshot snap){final s=createSession(snap.puzzle);for(final p in snap.placements.values){if(!_valid(s,p))throw ArgumentError('Invalid Battleships snapshot');s.placements[p.shipIndex]=p;}s.moves=snap.moves;return s;}
  @override BattleshipsResult finish(BattleshipsSession s)=>BattleshipsResult(completed:validate(s).isComplete,moves:s.moves);
}

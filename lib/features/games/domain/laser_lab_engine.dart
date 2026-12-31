import 'engine_contract.dart';
class LaserCell {const LaserCell(this.row,this.column);final int row,column;@override bool operator==(Object o)=>o is LaserCell&&o.row==row&&o.column==column;@override int get hashCode=>Object.hash(row,column);}
enum LaserDirection {up,right,down,left}
enum LaserMirror {slash,backslash}
class LaserPuzzle {
  LaserPuzzle({required this.width,required this.height,required this.source,required this.direction,required this.target,required Map<LaserCell,LaserMirror> mirrors,required Set<LaserCell> walls})
      :mirrors=Map.unmodifiable(mirrors),walls=Set.unmodifiable(walls){
    bool inside(LaserCell c)=>c.row>=0&&c.row<height&&c.column>=0&&c.column<width;
    if(width<1||height<1||!inside(source)||!inside(target)||source==target||this.mirrors.keys.any((c)=>!inside(c)||c==source||c==target)||this.walls.any((c)=>!inside(c)||c==source||c==target)||this.mirrors.keys.any(this.walls.contains))throw ArgumentError('Invalid Laser puzzle');
  }
  final int width,height;final LaserCell source,target;final LaserDirection direction;final Map<LaserCell,LaserMirror> mirrors;final Set<LaserCell> walls;
}
class LaserSession {LaserSession({required this.puzzle,required Map<LaserCell,LaserMirror> mirrors}):mirrors=Map.of(mirrors);final LaserPuzzle puzzle;final Map<LaserCell,LaserMirror> mirrors;int rotations=0;}
class LaserMove {const LaserMove(this.cell);final LaserCell cell;}
class LaserTrace {const LaserTrace({required this.path,required this.reachedTarget,required this.loopDetected,required this.blocked});final List<LaserCell> path;final bool reachedTarget,loopDetected,blocked;}
class LaserSnapshot {const LaserSnapshot({required this.puzzle,required this.mirrors,required this.rotations});final LaserPuzzle puzzle;final Map<LaserCell,LaserMirror> mirrors;final int rotations;}
class LaserResult {const LaserResult({required this.completed,required this.rotations,required this.trace});final bool completed;final int rotations;final LaserTrace trace;}
class LaserLabEngine implements StatefulGameEngine<LaserSession,LaserPuzzle,LaserMove,LaserSnapshot,LaserResult>{
  @override String get gameId=>'laser_lab';@override Future<void> initialize() async {}
  @override LaserSession createSession(LaserPuzzle p)=>LaserSession(puzzle:p,mirrors:p.mirrors);
  LaserCell _step(LaserCell c,LaserDirection d)=>switch(d){LaserDirection.up=>LaserCell(c.row-1,c.column),LaserDirection.right=>LaserCell(c.row,c.column+1),LaserDirection.down=>LaserCell(c.row+1,c.column),LaserDirection.left=>LaserCell(c.row,c.column-1)};
  LaserDirection _reflect(LaserDirection d,LaserMirror m){
    if(m==LaserMirror.slash)return switch(d){LaserDirection.up=>LaserDirection.right,LaserDirection.right=>LaserDirection.up,LaserDirection.down=>LaserDirection.left,LaserDirection.left=>LaserDirection.down};
    return switch(d){LaserDirection.up=>LaserDirection.left,LaserDirection.left=>LaserDirection.up,LaserDirection.down=>LaserDirection.right,LaserDirection.right=>LaserDirection.down};
  }
  LaserTrace trace(LaserSession s){
    final p=s.puzzle;var pos=p.source;var dir=p.direction;final path=<LaserCell>[pos];final seen=<String>{'${pos.row},${pos.column},${dir.index}'};
    while(true){final n=_step(pos,dir);if(n.row<0||n.row>=p.height||n.column<0||n.column>=p.width||p.walls.contains(n))return LaserTrace(path:List.unmodifiable(path),reachedTarget:false,loopDetected:false,blocked:true);
      pos=n;path.add(pos);if(pos==p.target)return LaserTrace(path:List.unmodifiable(path),reachedTarget:true,loopDetected:false,blocked:false);
      if(!seen.add('${pos.row},${pos.column},${dir.index}'))return LaserTrace(path:List.unmodifiable(path),reachedTarget:false,loopDetected:true,blocked:false);
      final mirror=s.mirrors[pos];if(mirror!=null)dir=_reflect(dir,mirror);
    }
  }
  @override MoveOutcome<LaserSession> applyMove(LaserSession s,LaserMove m){final mirror=s.mirrors[m.cell];if(mirror==null)return MoveOutcome(accepted:false,session:s,message:'no_mirror');s.mirrors[m.cell]=mirror==LaserMirror.slash?LaserMirror.backslash:LaserMirror.slash;s.rotations++;return MoveOutcome(accepted:true,session:s);}
  @override ValidationOutcome validate(LaserSession s){final t=trace(s);return ValidationOutcome(isValid:!t.loopDetected,isComplete:t.reachedTarget,message:t.reachedTarget?'solved':t.loopDetected?'loop':'target_not_reached');}
  @override
  HintOutcome generateHint(LaserSession session, HintLevel level) {
    final currentTrace = trace(session);
    if (currentTrace.reachedTarget) {
      return const HintOutcome(
        available: false,
        message: 'no_hint_available',
      );
    }
    for (final cell in currentTrace.path) {
      final mirror = session.mirrors[cell];
      if (mirror == null) continue;
      final mirrors = Map<LaserCell, LaserMirror>.from(session.mirrors)
        ..[cell] = mirror == LaserMirror.slash
            ? LaserMirror.backslash
            : LaserMirror.slash;
      final candidate = LaserSession(
        puzzle: session.puzzle,
        mirrors: mirrors,
      );
      if (trace(candidate).reachedTarget) {
        return HintOutcome(
          available: true,
          message: 'laser_flip_mirror',
          row: cell.row,
          column: cell.column,
          detail: 'اقلب المرآة في الصف ${cell.row + 1} والعمود ${cell.column + 1}؛ هذا الاتجاه يوجّه الشعاع مباشرة إلى الهدف.',
        );
      }
    }
    LaserCell? firstMirror;
    for (final cell in currentTrace.path) {
      if (session.mirrors.containsKey(cell)) {
        firstMirror = cell;
        break;
      }
    }
    if (firstMirror == null) {
      return const HintOutcome(
        available: false,
        message: 'no_hint_available',
      );
    }
    return HintOutcome(
      available: true,
      message: 'consider_mirror_orientation',
      row: firstMirror.row,
      column: firstMirror.column,
      detail: 'اختبر الاتجاه المعاكس للمرآة عند الصف ${firstMirror.row + 1} والعمود ${firstMirror.column + 1}، ثم راقب مسار الضوء.',
    );
  }
  @override LaserSnapshot saveSession(LaserSession s)=>LaserSnapshot(puzzle:s.puzzle,mirrors:Map.unmodifiable(s.mirrors),rotations:s.rotations);
  @override LaserSession restoreSession(LaserSnapshot snap){if(snap.mirrors.keys.any((c)=>!snap.puzzle.mirrors.containsKey(c)))throw ArgumentError('Unknown mirror');return LaserSession(puzzle:snap.puzzle,mirrors:snap.mirrors)..rotations=snap.rotations;}
  @override LaserResult finish(LaserSession s){final t=trace(s);return LaserResult(completed:t.reachedTarget,rotations:s.rotations,trace:t);}
}

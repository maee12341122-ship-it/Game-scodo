import 'engine_contract.dart';
class TangramPoint {const TangramPoint(this.x,this.y);final int x,y;}
class TangramPieceDefinition {TangramPieceDefinition({required this.id,required List<TangramPoint> vertices}):vertices=List.unmodifiable(vertices){if(id.isEmpty||this.vertices.length<3||_area(this.vertices)==0)throw ArgumentError('Invalid polygon');}final String id;final List<TangramPoint> vertices;static int _area(List<TangramPoint> p){var a=0;for(var i=0;i<p.length;i++){final n=p[(i+1)%p.length];a+=p[i].x*n.y-n.x*p[i].y;}return a.abs();}}
class TangramPlacement {const TangramPlacement({required this.x,required this.y,this.turns=0,this.flipped=false});final int x,y,turns;final bool flipped;}
class TangramPuzzle {TangramPuzzle({required List<TangramPoint> target,required List<TangramPieceDefinition> pieces}):target=List.unmodifiable(target),pieces=List.unmodifiable(pieces){if(this.target.length<3||this.pieces.isEmpty||this.pieces.map((p)=>p.id).toSet().length!=this.pieces.length||this.pieces.fold<int>(0,(s,p)=>s+TangramPieceDefinition._area(p.vertices))!=TangramPieceDefinition._area(this.target))throw ArgumentError('Target and piece areas must match');}final List<TangramPoint> target;final List<TangramPieceDefinition> pieces;}
class TangramSession {TangramSession({required this.puzzle});final TangramPuzzle puzzle;final Map<String,TangramPlacement> placements={};int moves=0;}
class TangramMove {const TangramMove({required this.pieceId,required this.x,required this.y,this.turns=0,this.flipped=false});final String pieceId;final int x,y,turns;final bool flipped;}
class TangramSnapshot {const TangramSnapshot({required this.puzzle,required this.placements,required this.moves});final TangramPuzzle puzzle;final Map<String,TangramPlacement> placements;final int moves;}
class TangramResult {const TangramResult({required this.completed,required this.moves});final bool completed;final int moves;}
class _D {const _D(this.x,this.y);final double x,y;}
class TangramEngine implements StatefulGameEngine<TangramSession,TangramPuzzle,TangramMove,TangramSnapshot,TangramResult>{
  static const e=0.000001;@override String get gameId=>'tangram';@override Future<void> initialize() async {}
  @override TangramSession createSession(TangramPuzzle p)=>TangramSession(puzzle:p);
  List<_D> _transform(TangramPieceDefinition p,TangramPlacement t)=>p.vertices.map((v){var x=v.x.toDouble(),y=v.y.toDouble();if(t.flipped)x=-x;for(var i=0;i<t.turns;i++){final old=x;x=-y;y=old;}return _D(x+t.x,y+t.y);}).toList();
  double _ori(_D a,_D b,_D c)=>(b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x);
  bool _on(_D a,_D b,_D p)=>_ori(a,b,p).abs()<e&&p.x>=_min(a.x,b.x)-e&&p.x<=_max(a.x,b.x)+e&&p.y>=_min(a.y,b.y)-e&&p.y<=_max(a.y,b.y)+e;
  double _min(double a,double b)=>a<b?a:b;double _max(double a,double b)=>a>b?a:b;
  int _loc(_D p,List<_D> poly){var inside=false;for(var i=0;i<poly.length;i++){final a=poly[i],b=poly[(i+1)%poly.length];if(_on(a,b,p))return 0;if((a.y>p.y)!=(b.y>p.y)){final x=(b.x-a.x)*(p.y-a.y)/(b.y-a.y)+a.x;if(p.x<x)inside=!inside;}}return inside?1:-1;}
  bool _cross(_D a,_D b,_D c,_D d){final x=_ori(a,b,c),y=_ori(a,b,d),z=_ori(c,d,a),w=_ori(c,d,b);return ((x>e&&y< -e)||(x< -e&&y>e))&&((z>e&&w< -e)||(z< -e&&w>e));}
  _D _centroid(List<_D> polygon) {
    final x = polygon.fold<double>(0, (sum, point) => sum + point.x) / polygon.length;
    final y = polygon.fold<double>(0, (sum, point) => sum + point.y) / polygon.length;
    return _D(x, y);
  }
  bool _overlap(List<_D> a, List<_D> b) {
    for (var i = 0; i < a.length; i++) {
      for (var j = 0; j < b.length; j++) {
        if (_cross(a[i], a[(i + 1) % a.length], b[j], b[(j + 1) % b.length])) {
          return true;
        }
      }
    }
    return a.any((point) => _loc(point, b) == 1) ||
        b.any((point) => _loc(point, a) == 1) ||
        _loc(_centroid(a), b) == 1 ||
        _loc(_centroid(b), a) == 1;
  }
  double _area(List<_D>p){var a=0.0;for(var i=0;i<p.length;i++){final n=p[(i+1)%p.length];a+=p[i].x*n.y-n.x*p[i].y;}return a.abs();}
  Map<String,List<_D>> _polys(TangramSession s,{String? replace,TangramPlacement? placement}){final m=<String,List<_D>>{};for(final p in s.puzzle.pieces){final t=p.id==replace?placement:s.placements[p.id];if(t!=null)m[p.id]=_transform(p,t);}return m;}
  bool _inside(List<_D>p,List<_D>target)=>p.every((v)=>_loc(v,target)>=0);
  @override MoveOutcome<TangramSession> applyMove(TangramSession s,TangramMove m){final p=s.puzzle.pieces.where((p)=>p.id==m.pieceId);if(p.isEmpty||m.turns<0||m.turns>3)return MoveOutcome(accepted:false,session:s,message:'invalid_piece');final t=TangramPlacement(x:m.x,y:m.y,turns:m.turns,flipped:m.flipped);final polys=_polys(s,replace:m.pieceId,placement:t),target=s.puzzle.target.map((p)=>_D(p.x.toDouble(),p.y.toDouble())).toList(),candidate=polys[m.pieceId]!;if(!_inside(candidate,target)||polys.entries.any((e)=>e.key!=m.pieceId&&_overlap(candidate,e.value)))return MoveOutcome(accepted:false,session:s,message:'invalid_geometry');s.placements[m.pieceId]=t;s.moves++;return MoveOutcome(accepted:true,session:s);}
  @override ValidationOutcome validate(TangramSession s){if(s.placements.length!=s.puzzle.pieces.length)return const ValidationOutcome(isValid:true,isComplete:false,message:'pieces_remaining');final target=s.puzzle.target.map((p)=>_D(p.x.toDouble(),p.y.toDouble())).toList(),polys=_polys(s);final list=polys.values.toList();if(list.any((p)=>!_inside(p,target)))return const ValidationOutcome(isValid:false,isComplete:false,message:'outside_target');for(var i=0;i<list.length;i++){for(var j=i+1;j<list.length;j++){if(_overlap(list[i],list[j]))return const ValidationOutcome(isValid:false,isComplete:false,message:'piece_overlap');}}final area=list.fold<double>(0,(a,p)=>a+_area(p));final solved=(area-_area(target)).abs()<e;return ValidationOutcome(isValid:true,isComplete:solved,message:solved?'solved':'not_covered');}
  @override
  HintOutcome generateHint(TangramSession session, HintLevel level) {
    for (final piece in session.puzzle.pieces) {
      if (session.placements.containsKey(piece.id)) continue;
      return HintOutcome(
        available: true,
        message: 'consider_shape_and_open_area',
        value: session.puzzle.pieces.indexOf(piece),
        detail: 'ابدأ بالقطعة ${piece.id}. قارن أضلاعها بالمساحة المفتوحة، ثم جرّب تدويرها أو قلبها قبل تثبيتها.',
      );
    }
    return const HintOutcome(
      available: false,
      message: 'no_hint_available',
    );
  }
  @override TangramSnapshot saveSession(TangramSession s)=>TangramSnapshot(puzzle:s.puzzle,placements:Map.unmodifiable(s.placements),moves:s.moves);
  @override TangramSession restoreSession(TangramSnapshot snap){final s=createSession(snap.puzzle);for(final e in snap.placements.entries){if(!snap.puzzle.pieces.any((p)=>p.id==e.key)||e.value.turns<0||e.value.turns>3)throw ArgumentError('Invalid snapshot');s.placements[e.key]=e.value;}if(!_valid(s))throw ArgumentError('Invalid tangram geometry');s.moves=snap.moves;return s;}
  bool _valid(TangramSession s){if(s.placements.isEmpty)return true;final t=s.puzzle.target.map((p)=>_D(p.x.toDouble(),p.y.toDouble())).toList(),ps=_polys(s).values.toList();return ps.every((p)=>_inside(p,t))&&!_hasOverlap(ps);}
  bool _hasOverlap(List<List<_D>> ps){for(var i=0;i<ps.length;i++){for(var j=i+1;j<ps.length;j++){if(_overlap(ps[i],ps[j]))return true;}}return false;}
  @override TangramResult finish(TangramSession s)=>TangramResult(completed:validate(s).isComplete,moves:s.moves);
}

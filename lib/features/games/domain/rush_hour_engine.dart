import 'dart:collection';
import 'engine_contract.dart';

enum VehicleAxis { horizontal, vertical }
class RushHourVehicle {
  const RushHourVehicle({required this.id, required this.length, required this.axis, required this.row, required this.column});
  final String id; final int length; final VehicleAxis axis; final int row; final int column;
  RushHourVehicle moved(int d) => RushHourVehicle(
    id:id,length:length,axis:axis,row:row+(axis==VehicleAxis.vertical?d:0),
    column:column+(axis==VehicleAxis.horizontal?d:0));
}
class RushHourPuzzle {
  RushHourPuzzle({required this.size,required this.exitRow,required this.targetVehicleId,required List<RushHourVehicle> vehicles})
      : vehicles=List.unmodifiable(vehicles) {
    if(size<4||exitRow<0||exitRow>=size||this.vehicles.isEmpty||
      this.vehicles.map((v)=>v.id).toSet().length!=this.vehicles.length) throw ArgumentError('Invalid Rush Hour puzzle');
    final t=this.vehicles.where((v)=>v.id==targetVehicleId);
    if(t.length!=1||t.single.axis!=VehicleAxis.horizontal||t.single.row!=exitRow) throw ArgumentError('Invalid target car');
    for(final v in this.vehicles){if(v.length<2||v.length>3||!inside(v)) throw ArgumentError('Vehicle out of bounds');}
    for(var i=0;i<this.vehicles.length;i++){for(var j=i+1;j<this.vehicles.length;j++){if(overlap(this.vehicles[i],this.vehicles[j])) throw ArgumentError('Initial vehicle overlap');}}
  }
  final int size,exitRow; final String targetVehicleId; final List<RushHourVehicle> vehicles;
  bool inside(RushHourVehicle v)=>v.row>=0&&v.column>=0&&v.row+(v.axis==VehicleAxis.vertical?v.length:1)<=size&&v.column+(v.axis==VehicleAxis.horizontal?v.length:1)<=size;
  static bool overlap(RushHourVehicle a,RushHourVehicle b){
    for(var i=0;i<a.length;i++){final ar=a.row+(a.axis==VehicleAxis.vertical?i:0), ac=a.column+(a.axis==VehicleAxis.horizontal?i:0);
      for(var j=0;j<b.length;j++){final br=b.row+(b.axis==VehicleAxis.vertical?j:0), bc=b.column+(b.axis==VehicleAxis.horizontal?j:0);if(ar==br&&ac==bc)return true;}}
    return false;
  }
}
class RushHourSession {
  RushHourSession({required this.puzzle,required Map<String,RushHourVehicle> vehicles}):vehicles=Map.of(vehicles);
  final RushHourPuzzle puzzle; final Map<String,RushHourVehicle> vehicles; int moves=0;
  bool get isComplete {final v=vehicles[puzzle.targetVehicleId]!;return v.column+v.length==puzzle.size;}
}
class RushHourMove {const RushHourMove(this.vehicleId,this.distance);final String vehicleId;final int distance;}
class RushHourSnapshot {const RushHourSnapshot({required this.puzzle,required this.vehicles,required this.moves});final RushHourPuzzle puzzle;final Map<String,RushHourVehicle> vehicles;final int moves;}
class RushHourResult {const RushHourResult({required this.completed,required this.moves});final bool completed;final int moves;}
class RushHourEngine implements StatefulGameEngine<RushHourSession,RushHourPuzzle,RushHourMove,RushHourSnapshot,RushHourResult>{
  @override String get gameId=>'rush_hour';
  @override Future<void> initialize() async {}
  @override RushHourSession createSession(RushHourPuzzle p)=>RushHourSession(puzzle:p,vehicles:{for(final v in p.vehicles)v.id:v});
  bool _overlap(RushHourVehicle a,RushHourVehicle b)=>RushHourPuzzle.overlap(a,b);
  @override MoveOutcome<RushHourSession> applyMove(RushHourSession s,RushHourMove m){
    final v=s.vehicles[m.vehicleId];if(v==null||m.distance==0)return MoveOutcome(accepted:false,session:s,message:'invalid_move');
    final d=m.distance.sign.toInt();for(var step=1;step<=m.distance.abs();step++){
      final next=v.moved(d*step);if(!s.puzzle.inside(next)||s.vehicles.entries.any((e)=>e.key!=v.id&&_overlap(next,e.value)))return MoveOutcome(accepted:false,session:s,message:'path_blocked');
    }
    s.vehicles[v.id]=v.moved(m.distance);s.moves++;return MoveOutcome(accepted:true,session:s);
  }
  String _key(RushHourPuzzle p,Map<String,RushHourVehicle> state)=>p.vehicles.map((v){final c=state[v.id]!;return '${c.row},${c.column}';}).join(';');
  int? minimumMovesToExit(RushHourPuzzle p){
    final initial=createSession(p);if(initial.isComplete)return 0;
    final q=Queue<(Map<String,RushHourVehicle>,int)>()..add((initial.vehicles,0));
    final seen=<String>{_key(p,initial.vehicles)};
    while(q.isNotEmpty){final (state,depth)=q.removeFirst();for(final template in p.vehicles){final current=state[template.id]!;
      for(final dir in [-1,1]){for(var d=1;;d++){final next=current.moved(dir*d);
        if(!p.inside(next)||state.entries.any((e)=>e.key!=current.id&&_overlap(next,e.value)))break;
        final copy=Map<String,RushHourVehicle>.from(state)..[current.id]=next;
        if(RushHourSession(puzzle:p,vehicles:copy).isComplete)return depth+1;
        if(seen.add(_key(p,copy)))q.add((copy,depth+1));
      }}
    }}return null;
  }
  @override ValidationOutcome validate(RushHourSession s)=>ValidationOutcome(isValid:true,isComplete:s.isComplete,message:s.isComplete?'solved':'incomplete');
  RushHourMove? nextMoveTowardExit(RushHourSession session) {
    if (session.isComplete) return null;
    final puzzle = session.puzzle;
    final queue = Queue<({Map<String, RushHourVehicle> vehicles, RushHourMove? firstMove})>()
      ..add((vehicles: Map<String, RushHourVehicle>.from(session.vehicles), firstMove: null));
    final seen = <String>{_key(puzzle, session.vehicles)};

    while (queue.isNotEmpty) {
      final current = queue.removeFirst();
      for (final template in puzzle.vehicles) {
        final vehicle = current.vehicles[template.id]!;
        for (final direction in <int>[-1, 1]) {
          for (var distance = 1;; distance++) {
            final moved = vehicle.moved(direction * distance);
            if (!puzzle.inside(moved) ||
                current.vehicles.entries.any(
                  (entry) =>
                      entry.key != vehicle.id && _overlap(moved, entry.value),
                )) {
              break;
            }
            final nextVehicles = Map<String, RushHourVehicle>.from(current.vehicles)
              ..[vehicle.id] = moved;
            final move = RushHourMove(vehicle.id, direction * distance);
            final firstMove = current.firstMove ?? move;
            if (RushHourSession(puzzle: puzzle, vehicles: nextVehicles).isComplete) {
              return firstMove;
            }
            final key = _key(puzzle, nextVehicles);
            if (seen.add(key)) {
              queue.add((vehicles: nextVehicles, firstMove: firstMove));
            }
          }
        }
      }
    }
    return null;
  }

  @override
  HintOutcome generateHint(RushHourSession session, HintLevel level) {
    final move = nextMoveTowardExit(session);
    if (move == null) {
      return const HintOutcome(
        available: false,
        message: 'rush_hour_no_solution_found',
      );
    }
    final vehicle = session.vehicles[move.vehicleId]!;
    final direction = vehicle.axis == VehicleAxis.horizontal
        ? (move.distance < 0 ? 'يسار' : 'يمين')
        : (move.distance < 0 ? 'أعلى' : 'أسفل');
    final vehicleName = switch (move.vehicleId) {
      'red' => 'الحمراء',
      'blue' => 'الزرقاء',
      _ => 'المحددة',
    };
    return HintOutcome(
      available: true,
      message: 'rush_hour_move_vehicle',
      row: vehicle.row,
      column: vehicle.column,
      value: move.distance.sign,
      detail: 'حرّك المركبة $vehicleName باتجاه $direction لفتح المسار نحو المخرج.',
    );
  }
  @override RushHourSnapshot saveSession(RushHourSession s)=>RushHourSnapshot(puzzle:s.puzzle,vehicles:Map.unmodifiable(s.vehicles),moves:s.moves);
  @override RushHourSession restoreSession(RushHourSnapshot snap){
    if(snap.vehicles.length!=snap.puzzle.vehicles.length||snap.puzzle.vehicles.any((v)=>snap.vehicles[v.id]==null||!snap.puzzle.inside(snap.vehicles[v.id]!)))throw ArgumentError('Invalid Rush Hour snapshot');
    final list=snap.vehicles.values.toList();for(var i=0;i<list.length;i++){for(var j=i+1;j<list.length;j++){if(_overlap(list[i],list[j]))throw ArgumentError('Overlapping snapshot vehicles');}}
    return RushHourSession(puzzle:snap.puzzle,vehicles:snap.vehicles)..moves=snap.moves;
  }
  @override RushHourResult finish(RushHourSession s)=>RushHourResult(completed:s.isComplete,moves:s.moves);
}

import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/rush_hour_engine.dart';
import 'package:mind_orbit/features/games/domain/engine_contract.dart';
void main(){
 RushHourPuzzle puzzle()=>RushHourPuzzle(size:6,exitRow:2,targetVehicleId:'red',vehicles:const [
  RushHourVehicle(id:'red',length:2,axis:VehicleAxis.horizontal,row:2,column:0),
  RushHourVehicle(id:'blue',length:2,axis:VehicleAxis.vertical,row:0,column:5),
 ]);
 test('slides target to exit and computes minimum slide count',(){final e=RushHourEngine(),s=e.createSession(puzzle());expect(e.applyMove(s,const RushHourMove('red',4)).accepted,isTrue);expect(s.isComplete,isTrue);expect(e.minimumMovesToExit(puzzle()),1);});
 test('rejects a path crossing another vehicle',(){final p=RushHourPuzzle(size:6,exitRow:2,targetVehicleId:'red',vehicles:const [RushHourVehicle(id:'red',length:2,axis:VehicleAxis.horizontal,row:2,column:0),RushHourVehicle(id:'blue',length:2,axis:VehicleAxis.vertical,row:1,column:3)]);final e=RushHourEngine(),s=e.createSession(p);expect(e.applyMove(s,const RushHourMove('red',4)).accepted,isFalse);});
 test('finds and explains the first move in a solvable traffic puzzle',(){
  final p=RushHourPuzzle(size:6,exitRow:2,targetVehicleId:'red',vehicles:const [
   RushHourVehicle(id:'red',length:2,axis:VehicleAxis.horizontal,row:2,column:0),
   RushHourVehicle(id:'blue',length:2,axis:VehicleAxis.vertical,row:1,column:3),
  ]);
  final e=RushHourEngine(),s=e.createSession(p);
  final hint=e.generateHint(s,HintLevel.direction);
  expect(hint.available,isTrue);
  expect(hint.message,'rush_hour_move_vehicle');
  expect(hint.detail,contains('الزرقاء'));
  expect(hint.detail,contains('أعلى'));
  expect(hint.row,1);
  expect(hint.column,3);
  expect(hint.value,-1);
  expect(e.applyMove(s,const RushHourMove('blue',-1)).accepted,isTrue);
  expect(e.applyMove(s,const RushHourMove('red',4)).accepted,isTrue);
  expect(s.isComplete,isTrue);
 });
 test('restores the vehicle position',(){final e=RushHourEngine(),s=e.createSession(puzzle());e.applyMove(s,const RushHourMove('red',1));expect(e.restoreSession(e.saveSession(s)).vehicles['red']!.column,1);});
}

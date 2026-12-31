import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/battleships_engine.dart';
void main(){
 test('verifies fleet against row and column totals',(){final p=BattleshipsPuzzle(width:2,height:2,fleet:const [2],rowCounts:const [2,0],columnCounts:const [1,1]);final e=BattleshipsEngine(),s=e.createSession(p);expect(e.applyMove(s,const BattleshipsMove(shipIndex:0,row:0,column:0,horizontal:true)).accepted,isTrue);expect(e.validate(s).isComplete,isTrue);});
 test('rejects diagonal ship contact',(){final p=BattleshipsPuzzle(width:2,height:2,fleet:const [1,1],rowCounts:const [1,1],columnCounts:const [1,1]);final e=BattleshipsEngine(),s=e.createSession(p);e.applyMove(s,const BattleshipsMove(shipIndex:0,row:0,column:0,horizontal:true));expect(e.applyMove(s,const BattleshipsMove(shipIndex:1,row:1,column:1,horizontal:true)).accepted,isFalse);});
 test('restores placed ships',(){final p=BattleshipsPuzzle(width:2,height:2,fleet:const [2],rowCounts:const [2,0],columnCounts:const [1,1]);final e=BattleshipsEngine(),s=e.createSession(p);e.applyMove(s,const BattleshipsMove(shipIndex:0,row:0,column:0,horizontal:true));expect(e.validate(e.restoreSession(e.saveSession(s))).isComplete,isTrue);});
}

import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/tangram_engine.dart';
void main(){
 TangramPuzzle puzzle()=>TangramPuzzle(target:const [TangramPoint(0,0),TangramPoint(2,0),TangramPoint(2,1),TangramPoint(0,1)],pieces:[
  TangramPieceDefinition(id:'a',vertices:const [TangramPoint(0,0),TangramPoint(1,0),TangramPoint(1,1),TangramPoint(0,1)]),
  TangramPieceDefinition(id:'b',vertices:const [TangramPoint(0,0),TangramPoint(1,0),TangramPoint(1,1),TangramPoint(0,1)]),
 ]);
 test('fits polygon pieces into target without overlap',(){final e=TangramEngine(),s=e.createSession(puzzle());expect(e.applyMove(s,const TangramMove(pieceId:'a',x:0,y:0)).accepted,isTrue);expect(e.applyMove(s,const TangramMove(pieceId:'b',x:1,y:0)).accepted,isTrue);expect(e.validate(s).isComplete,isTrue);});
 test('rejects overlapping or outside pieces',(){final e=TangramEngine(),s=e.createSession(puzzle());e.applyMove(s,const TangramMove(pieceId:'a',x:0,y:0));expect(e.applyMove(s,const TangramMove(pieceId:'b',x:0,y:0)).accepted,isFalse);expect(e.applyMove(s,const TangramMove(pieceId:'b',x:2,y:0)).accepted,isFalse);});
 test('restores a saved arrangement',(){final e=TangramEngine(),s=e.createSession(puzzle());e.applyMove(s,const TangramMove(pieceId:'a',x:0,y:0));final restored=e.restoreSession(e.saveSession(s));expect(restored.placements,contains('a'));});
}

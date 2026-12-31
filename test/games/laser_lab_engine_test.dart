import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/laser_lab_engine.dart';
void main(){
 test('reflects beam to target',(){final p=LaserPuzzle(width:3,height:3,source:const LaserCell(1,0),direction:LaserDirection.right,target:const LaserCell(0,1),mirrors:{LaserCell(1,1):LaserMirror.slash},walls:{});final e=LaserLabEngine(),s=e.createSession(p);expect(e.trace(s).reachedTarget,isTrue);});
 test('detects a repeated state loop',(){
   final p=LaserPuzzle(
     width:3,height:3,
     source:const LaserCell(1,0),
     direction:LaserDirection.up,
     target:const LaserCell(0,2),
     mirrors:{
       const LaserCell(0,0):LaserMirror.slash,
       const LaserCell(0,1):LaserMirror.backslash,
       const LaserCell(2,0):LaserMirror.backslash,
       const LaserCell(2,1):LaserMirror.slash,
     },
     walls:{},
   );
   expect(LaserLabEngine().trace(LaserLabEngine().createSession(p)).loopDetected,isTrue);
 });
 test('rotates and restores mirror orientation',(){final p=LaserPuzzle(width:3,height:3,source:const LaserCell(1,0),direction:LaserDirection.right,target:const LaserCell(2,1),mirrors:{LaserCell(1,1):LaserMirror.slash},walls:{});final e=LaserLabEngine(),s=e.createSession(p);e.applyMove(s,const LaserMove(LaserCell(1,1)));expect(e.restoreSession(e.saveSession(s)).mirrors[const LaserCell(1,1)],LaserMirror.backslash);});
}

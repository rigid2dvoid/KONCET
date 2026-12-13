import 'package:flutter_test/flutter_test.dart';
import 'package:koncet/src/topology/models.dart';
import 'package:koncet/src/topology/starter.dart';

void main() {
  test('starter topology parses into the canvas model', () {
    final document = TopologyDocument.parse(starterTopologyJson());

    expect(document.zones.length, 1);
    expect(document.nodes.length, 1);
    expect(document.services.single.replicas, 2);
    expect(document.components.length, 3);
    expect(document.edges.length, 3);
    expect(document.zoneOf('svc_api'), 'zone_public');
    expect(document.displayName('cmp_db'), 'primary');
    expect(document.service('svc_api')?.ports, [8080]);
  });
}

import 'dart:async';

import 'package:rc_core/rc_core.dart';

import 'agent_gateway.dart';
import 'agent_session.dart';

/// Eşleşmiş ajanın bütün bilinen adreslerini ([PairedAgent.addresses]) **aynı anda**
/// dener; ilk açılan oturumu ve adresini döner, geç açılanları kapatır. Sırayla denemek
/// dışarıdayken ulaşılamayan yerel IP'de her seferinde zaman aşımı kadar beklerdi.
///
/// Hepsi başarısızsa **birincil** adresin hatası fırlatılır: eski bir ek adreste artık
/// başka bir cihaz olabilir; onun parmak izi uyuşmazlığı yanıltıcı "kimlik değişti"
/// uyarısına dönüşmemeli.
Future<(AgentSession, AgentAddress)> openAnyAddress(
  AgentGateway gateway,
  PairedAgent agent,
) {
  final addresses = agent.addresses;
  final done = Completer<(AgentSession, AgentAddress)>();
  Object? primaryError;
  StackTrace? primaryTrace;
  var failed = 0;
  for (var i = 0; i < addresses.length; i++) {
    final address = addresses[i];
    gateway
        .open(agent.copyWith(host: address.host, port: address.port))
        .then(
          (s) {
            if (done.isCompleted) {
              s.close();
            } else {
              done.complete((s, address));
            }
          },
          onError: (Object e, StackTrace st) {
            if (i == 0) {
              primaryError = e;
              primaryTrace = st;
            }
            if (++failed == addresses.length && !done.isCompleted) {
              done.completeError(primaryError!, primaryTrace);
            }
          },
        );
  }
  return done.future;
}

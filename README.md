# Estoura-Balão Controller

Controle Flutter em paisagem com transporte local DEMO e conexão Android Bluetooth Classic SPP para ESP32. A conexão real depende de suporte Bluetooth SPP no firmware. Nenhuma indicação é confirmação de execução pelo robô.

## Executar

O projeto foi configurado com Flutter 3.50.0. Configure um dispositivo Android ou iOS e, na pasta deste projeto, execute:

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

Os diretórios nativos Android e iOS já estão incluídos. Para iOS é necessário macOS com Xcode. No computador de desenvolvimento, `flutter doctor` indicou licenças Android pendentes: revise e aceite-as executando `flutter doctor --android-licenses`. O aplicativo solicita orientação horizontal em tempo de execução.

Conecte o DEMO, toque em **LIGAR** e mova o joystick. Os valores exibidos e o histórico são locais; o heartbeat `H` aparece no mesmo histórico. A emergência bloqueia a movimentação até um novo toque em LIGAR. Desconectar e perder o toque zeram o controle.

Para Bluetooth no Android, ative o Bluetooth, pareie o ESP32 nas configurações do sistema e use **USAR BLUETOOTH** para escolher o dispositivo pareado. Conceda a permissão de dispositivos próximos quando solicitada. O firmware atual usa somente Serial USB e ainda não oferece Bluetooth: deve ser adaptado para SPP antes de uma conexão real. Bluetooth Classic não está implementado no iOS.

## Organização

- `lib/transport.dart` e `lib/bluetooth_transport.dart`: contrato de transporte, DEMO e Bluetooth Android.
- `android/app/src/main/kotlin/.../MainActivity.kt`: implementação Android do transporte SPP.
- `lib/controller.dart`: estado, temporizadores, comandos e bloqueios.
- `lib/motor_mixer.dart`: deadzone e mistura diferencial normalizada.
- `lib/joystick.dart`: componente de toque e cancelamento.
- `lib/main.dart`: tela, HUD e ciclo de vida.
- `test/`: testes de cálculo e comportamento do controlador.

## Integração futura

O firmware precisa implementar Bluetooth Classic SPP e receber o protocolo existente terminado em `\n`. O app usa o UUID padrão SPP; o nome e o endereço são escolhidos entre os dispositivos pareados, sem valores fictícios. O controlador serializa envios, substitui movimentos pendentes por valores mais recentes, prioriza parada e emergência na fila e bloqueia o controle se um envio falhar ou ultrapassar 800 ms. Uma escrita já iniciada não pode ser ultrapassada pela emergência. Antes de utilizar hardware, teste toda a integração com o firmware e seu failsafe. O protocolo atual não oferece confirmação ou telemetria de estado. A segurança do robô continua dependendo do failsafe do ESP32.

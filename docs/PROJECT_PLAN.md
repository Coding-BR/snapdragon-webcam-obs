# Plano do projeto

Este plano resume a especificação `projeto_snapdragon_webcam_obs_v3.pdf`. O PDF orienta a engenharia; não substitui o pedido atual. O escopo autorizado agora é criar o projeto nesta pasta e validar somente o que o NX809J consegue fazer sem a webcam.

## Estado da bancada

- Telefone: REDMAGIC 11 Pro / NX809J, Android 16, conectado por ADB.
- Webcam: EMEET S600L ainda não disponível.
- Fase corrente: fonte Camera2 interna, prévia local e métricas de quadros.
- Não afirmar captura UVC/HID, desempenho com a S600L, aceleração NPU ou qualidade de imagem da webcam antes de medir no hardware.

## Fases

### F0 — baseline no smartphone (agora)

- Abrir câmera interna por Camera2 e exibir prévia local.
- Medir FPS da análise, p95 dos intervalos entre quadros, tamanho YUV e luminância média aproximada.
- Evitar persistir quadros, vídeo ou dados faciais.
- Registrar modelo, Android, resolução negociada, duração, quedas observáveis e temperatura em medições futuras.

### F1 — captura USB/UVC (depende da S600L)

- USB Host/OTG, permissão explícita para o dispositivo e backend Android compatível com UVC.
- Enumerar interfaces, endpoints, formatos, intervalos e controles anunciados; mascarar número de série nos relatórios.
- Testar MJPEG e os modos disponíveis, desconexão, energia e hub alimentado.
- Usar somente controles documentados e valores dentro dos limites informados. Sem firmware, DFU, EEPROM ou registradores privados.
- Serializar acesso à câmera e restaurar controles legíveis quando a sessão encerrar.

### F2 — imagem e desempenho

- Estabelecer captura original antes de processamento.
- Comparar conversão de cor, redução moderada de ruído, tom e nitidez com caminho de bypass.
- Medir GPU Adreno primeiro; só explorar Vulkan/NPU quando houver ganho medido.
- Desligar efeitos caros quando houver aquecimento ou perda de quadros; nunca interferir na proteção térmica do Android.

### F3 — efeitos faciais locais

- Usar modelo pré-treinado e licenças compatíveis; sem treinar modelos.
- Corrigir orientação, crop, espelhamento e timestamp; descartar resultados atrasados.
- Se houver um modo de saída protegido, ele deve cobrir totalmente a face quando o rastreamento falhar, ficar obsoleto ou sair do quadro. Não apresentar a imagem crua como saída protegida.
- Manter quadros e landmarks localmente, sem serviços externos.

### F4 — saída para OBS

- Compor no telefone; codificar por MediaCodec; validar SRT/RTMP em rede local com OBS.
- H.264 como baseline; avaliar H.265 apenas com compatibilidade verificada.
- Medir latência e sincronização A/V, autenticar o transporte quando aplicável e restringir exposição de rede.
- Nenhum streaming está incluído no protótipo atual.

## Critérios da especificação

São metas posteriores que ainda não foram medidas:

- MVP com webcam: 1080p30 por 30 minutos, perda de quadros ≤1% e latência p95 ≤250 ms.
- Meta avançada: 1080p60 por 60 minutos, perda ≤1% e latência p95 ≤150 ms em LAN cabeada.
- Deriva A/V ≤50 ms.
- Comparações devem usar a mesma cena e incluir p50/p95/p99, temperatura, memória e uso de CPU/GPU/NPU.

## Limites de segurança e escopo

- Preservar o firmware original da câmera e não desbloquear bootloader para este projeto.
- Não fazer varredura de comandos HID nem escrever firmware, DFU, EEPROM ou registradores proprietários.
- A captura do telefone é somente um substituto para desenvolver e medir a infraestrutura Android; não comprova compatibilidade com a S600L.
- A prévia atual mostra a câmera localmente. Ela não é um modo de anonimização nem uma saída protegida.

## Referências Android

- [Camera preview com Camera2](https://developer.android.com/media/camera/camera2/camera-preview): orientação relativa do sensor, rotação da tela, escala e limites de `TextureView`.
- [Suporte a superfícies redimensionáveis](https://developer.android.com/codelabs/android-camera2-preview): cálculo de transformação e escala do preview.
- [Tratamento de edge-to-edge no Android 15](https://developer.android.com/codelabs/edge-to-edge): aplicação de insets para manter a interface fora das barras do sistema.

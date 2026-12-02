# Instruções para agentes

- Este repositório implementa a webcam USB no PC, com o REDMAGIC como processador remoto e o PC/OBS como destino. A câmera externa nunca se conecta ao telefone.
- Siga `docs/PROJECT_PLAN.md`; marque uma tarefa somente depois de registrar evidência pelo ID em `docs/TEST_RESULTS.md`.
- Use `docs/ARCHITECTURE.md` para decisões confirmadas e riscos ainda abertos. Não fixe protocolo/biblioteca sem prova M1.
- O protótipo Camera2 é legado e será removido em `AND-01`. Não use a câmera interna para testes do produto.
- Até a webcam S600L estar disponível, avance com fonte sintética. Não declarar suporte físico a UVC, HID, UAC, resolução ou FPS sem hardware real.
- Manter áudio/vídeo e métricas locais. Não adicionar upload/cloud, root, firmware, bootloader, comandos HID desconhecidos ou gravação de imagens pessoais.
- Todo modo protegido deve falhar fechado: nenhum quadro cru pode chegar ao OBS durante falha ou expiração do rastreamento.
- Fixar dependências e auditar licença, versões, modelos e redistribuição antes de incorporá-los.
- Ao concluir uma fase com sucesso, atualizar checklist e evidências, fazer commit e enviar ao GitHub.

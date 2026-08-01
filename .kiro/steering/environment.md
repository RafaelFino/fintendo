# Ambiente de Desenvolvimento

## Restrições de execução

- O Kiro **NÃO tem acesso a `sudo`**. Nunca execute comandos que requerem `sudo`.
- Para operações que normalmente precisam de root (montar partições, loop devices, etc.), use alternativas userspace:
  - `fuse2fs` para montar ext4 (com `-o fakeroot,offset=...`)
  - `fusefat` ou montagem via offset para FAT32
  - `sfdisk -d` para ler tabelas de partição (não precisa de sudo)
  - `mke2fs` com `-E offset=` para criar filesystems dentro de imagens
- Se uma operação realmente exigir sudo, informe o usuário e forneça o comando para ele executar manualmente.

## Shell

- `ls` foi substituído por `eza` neste sistema. Prefira `find`, `stat` ou `file` para listar arquivos.
- `/usr/sbin` pode não estar no PATH — adicione `export PATH="/usr/sbin:/sbin:$PATH"` em scripts que usem `fdisk`, `sfdisk`, `mke2fs`.

## Go build

- Ao compilar com `go build -o <saída>`, certifique-se que `<saída>` é um caminho de **arquivo**, não um diretório existente.

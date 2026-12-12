#!/usr/bin/env python3
"""Reconcile the clean advanced local web branch with the packaged Godot project.

One active app: Godot. Old web implementation stays in Git history, not a second
runnable project. Preserves Blender source, published GLB/WAV assets, reviews,
and exporters. All work is built in a temporary git worktree before replacing
anything in the user's existing repository checkout. Never resets or force-pushes.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile

BASE_COMMIT = 'd37203e6bf5e8b4295339b522619437f94d8b86a'
BACKUP_COMMIT = '7f52da2'
REPO_NAME = 'home-sweet-home'
EXPECTED_REMOTE = re.compile(r'^(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)(?:lucazcrus/home-sweet-home)(?:\.git)?/?$')
TEXT = {
    'hello': 'Home · reconciliação segura do projeto local com Godot',
    'failed': 'A operação foi interrompida antes de alterar o projeto original.'
}


class MigrationError(RuntimeError):
    pass


def run(args: list[str], cwd: Path | None = None, check: bool = True) -> subprocess.CompletedProcess[str]:
    result = subprocess.run(args, cwd=cwd, text=True, encoding='utf-8', stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if check and result.returncode:
        raise MigrationError(f"{ ' '.join(args[:3]) }: {result.stderr.strip() or result.stdout.strip()}")
    return result


def git(repo: Path, *args: str, check: bool = True) -> str:
    return run(['git', '-C', str(repo), *args], check=check).stdout.strip()


def assert_clean(repo: Path) -> None:
    if git(repo, 'status', '--porcelain=v1', '--untracked-files=all'):
        raise MigrationError('Há alterações ou arquivos não registrados. Commit ou preserve-os antes de continuar.')
    for flag in ['MERGE_HEAD', 'CHERRY_PICK_HEAD', 'REVERT_HEAD']:
        path = Path(git(repo, 'rev-parse', '--git-path', flag))
        if not path.is_absolute():
            path = repo / path
        if path.exists():
            raise MigrationError(f'Existe uma operação Git em andamento: {flag}.')


def ensure_ancestry(repo: Path, ancestor: str, descendant: str, msg: str) -> None:
    status = run(['git', '-C', str(repo), 'merge-base', '--is-ancestor', ancestor, descendant], check=False)
    if status.returncode:
        raise MigrationError(msg)


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open('rb') as stream:
        for part in iter(lambda: stream.read(1 << 20), b''):
            digest.update(part)
    return digest.hexdigest()


def safe_archive_extract(repo: Path, revision: str, prefixes: list[str], dest: Path) -> list[str]:
    # Only use paths that exist in this revision (older branches vary).
    prefixes = [prefix for prefix in prefixes if git(repo, 'ls-tree', '-r', '--name-only', revision, '--', prefix)]
    if not prefixes:
        return []
    # Streaming extraction avoids holding large .blend files in RAM.
    process = subprocess.Popen(
        ['git', '-C', str(repo), 'archive', '--format=tar', revision, *prefixes],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE,
    )
    paths: list[str] = []
    try:
        with tarfile.open(fileobj=process.stdout, mode='r|') as archive:
            for item in archive:
                name = PurePosixPath(item.name)
                if name.is_absolute() or '..' in name.parts or item.issym() or item.islnk():
                    raise MigrationError('Arquivo potencialmente inseguro no commit local: ' + item.name)
                if not item.isfile():
                    continue
                target = dest.joinpath(*name.parts)
                if target.exists():
                    original_hash = sha256(target)
                    digest = hashlib.sha256()
                    with archive.extractfile(item) as source:
                        for chunk in iter(lambda: source.read(1 << 20), b''):
                            digest.update(chunk)
                    if original_hash == digest.hexdigest():
                        continue
                    raise MigrationError('Os dois projetos têm alterações no mesmo caminho: ' + str(name))
                target.parent.mkdir(parents=True, exist_ok=True)
                with archive.extractfile(item) as source, target.open('wb') as output:
                    shutil.copyfileobj(source, output, length=1 << 20)
                paths.append(str(name))
        if process.wait() != 0:
            raise MigrationError('git archive falhou: ' + (process.stderr.read().decode(errors='replace')))
    finally:
        if process.poll() is None:
            process.kill()
            process.wait()
        if process.stdout:
            process.stdout.close()
        if process.stderr:
            process.stderr.close()
    return paths


def assets_from_local(repo: Path, revision: str, dest: Path) -> list[dict]:
    """Save authored GLB/audio in Godot only, not a second runnable web public/ tree."""
    names = git(repo, 'ls-tree', '-r', '--name-only', revision, '--', 'public/').splitlines()
    migrated: list[dict] = []
    for name in names:
        source = PurePosixPath(name)
        if source.suffix.lower() not in {'.glb', '.gltf', '.wav', '.ogg', '.mp3', '.png', '.jpg', '.jpeg', '.webp', '.hdr', '.exr'}:
            continue
        if not name.startswith('public/'):
            continue
        destination = Path('assets/imported') / name[len('public/'):]
        path = dest / destination
        if path.exists():
            raise MigrationError('Importação colidiria com outro asset: ' + str(destination))
        path.parent.mkdir(parents=True, exist_ok=True)
        process = subprocess.Popen(['git', '-C', str(repo), 'show', f'{revision}:{name}'], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        digest = hashlib.sha256()
        total = 0
        try:
            with path.open('wb') as output:
                while True:
                    chunk = process.stdout.read(1 << 20)
                    if not chunk:
                        break
                    total += len(chunk)
                    digest.update(chunk)
                    output.write(chunk)
            if process.wait() != 0:
                raise MigrationError('Falha ao recuperar: ' + name + ': ' + process.stderr.read().decode(errors='replace'))
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
            if process.stdout:
                process.stdout.close()
            if process.stderr:
                process.stderr.close()
        migrated.append({'source': name, 'godot': f'res://{destination.as_posix()}', 'size_bytes': total, 'sha256': digest.hexdigest()})
    return migrated


def generate_documentation(dest: Path, advanced: str, godot: str, imported: list[dict], preserved: list[str]) -> None:
    (dest / 'data').mkdir(exist_ok=True)
    manifest = {'schema_version': 1, 'advanced_source_commit': advanced, 'godot_source_commit': godot, 'assets': imported}
    (dest / 'data/imported_assets.json').write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')
    readable = '\n'.join(f"| `{a['source']}` | `{a['godot']}` | {a['size_bytes']:,} |" for a in imported)
    text = f'''# Home — conciliação entre a versão local e Godot

Este é um **único projeto ativo**, com `project.godot` na raiz. A versão web
original permanece no histórico Git, no commit `{advanced}`, e não é uma segunda
aplicação instalada. A base Godot foi incorporada a partir de `{godot}`.

## O que foi preservado

- Código web original e funcionalidades mais recentes: recuperáveis pelo commit
  `{advanced}` e pela branch de backup local; **ainda não são funcionalidades
  portadas** para Godot.
- Fontes Blender `.blend` e imagens de revisão: `assets/blender/`.
- Exportações originais GLB/áudio/imagens: `assets/imported/`.
- Documentação e scripts de geração: `docs/` e `tools/`.
- Dados de layout salvos pelo app macOS: não são alterados pela migração.
- Códigos Swift anteriores: preservados em `tools/macos/` quando existirem,
  mas não são incorporados automaticamente ao aplicativo Godot.

## Modelos prontos para avaliação, não substituídos às cegas

**IMPORTANTE:** copiar um GLB não significa que a escala, posição, materiais,
colisões ou animações foram verificados na engine. Os modelos importados são
preservados e passam a estar disponíveis para a próxima etapa de comparação.
Não se sobrepõem automaticamente à cena ativa para evitar duplicação da casa.

| Original | Local Godot | Tamanho (bytes) |
|---|---|---:|
{readable if readable else '| Nenhum asset encontrado | — | — |'}

## O que precisa de portabilidade funcional

- Comparar o layout/UI da versão React/Swift com os controles nativos Godot.
- Corrigir zoom, gesto no trackpad e entrada/caminhada usando teste no macOS.
- Revisar a luz (exposição, materiais e HDR) com fotos do app real.
- Importar modelos prioritários da sala e validar `transform`, LOD e texturas.
- Portar, se ainda fizerem sentido, os recursos web de mídia, Spotify, tempo,
  iluminação, materiais e recursos de simulação. **Nenhum deles é considerado
  implementado somente por preservar os arquivos.**

Total de arquivos antigos preservados no mesmo caminho: {len(preserved)}.
Total de assets convertidos para `res://assets/imported/`: {len(imported)}.
'''
    (dest / 'docs/MIGRATION_AUDIT.md').write_text(text, encoding='utf-8')


def main() -> int:
    parser = argparse.ArgumentParser(description='One-off Home Godot integration, without data loss or force push')
    parser.add_argument('project', type=Path, help='existing home-sweet-home directory')
    parser.add_argument('--bundle', type=Path, required=True, help='Godot source Git bundle')
    parser.add_argument('--checksum-file', type=Path, required=True, help='bundle sha256 file')
    parser.add_argument('--dry-run', action='store_true', help='validate all input and paths without changing the repo')
    parser.add_argument('--push', action='store_true', help='push main to origin only if it can be fast-forwarded')
    args = parser.parse_args()
    repo = args.project.expanduser().resolve()
    bundle = args.bundle.resolve()
    checksum_file = args.checksum_file.resolve()
    print(TEXT['hello'], flush=True)
    if not repo.is_dir() or not (repo / '.git').exists():
        raise MigrationError('Selecione a raiz da pasta existente home-sweet-home (com .git).')
    if not bundle.is_file() or not checksum_file.is_file():
        raise MigrationError('O pacote precisa incluir o bundle e seu SHA-256.')
    checksum = checksum_file.read_text(encoding='utf-8').strip().split()[0].lower()
    if not re.fullmatch('[0-9a-f]{64}', checksum) or sha256(bundle) != checksum:
        raise MigrationError('O checksum do bundle não confere. Não use este pacote.')
    git(repo, 'rev-parse', '--is-inside-work-tree')
    remote = git(repo, 'remote', 'get-url', 'origin')
    if not EXPECTED_REMOTE.match(remote):
        raise MigrationError(f'O projeto aponta para um repositório diferente: {remote}')
    branch = git(repo, 'branch', '--show-current')
    if branch != 'dev/living-room-blender':
        raise MigrationError('Esperava a branch dev/living-room-blender. Branch atual: ' + branch)
    assert_clean(repo)
    local_head = git(repo, 'rev-parse', 'HEAD')
    author_name = git(repo, 'show', '-s', '--format=%an', local_head)
    author_email = git(repo, 'show', '-s', '--format=%ae', local_head)
    if not author_name or not author_email:
        raise MigrationError('O commit de backup não contém identidade de autor para a integração.')
    if run(['git', '-C', str(repo), 'rev-parse', '--verify', f'{BACKUP_COMMIT}^{{commit}}'], check=False).returncode:
        raise MigrationError('Backup 7f52da2 não está disponível. Não é seguro continuar.')
    ensure_ancestry(repo, BACKUP_COMMIT, local_head, 'O backup 7f52da2 não pertence a esta branch.')
    ensure_ancestry(repo, BASE_COMMIT, local_head, 'Este projeto não descende da base que migramos.')
    contents = run(['git', 'bundle', 'list-heads', str(bundle), 'refs/heads/main']).stdout.strip().split()
    if len(contents) != 2 or contents[1] != 'refs/heads/main':
        raise MigrationError('O bundle não contém exatamente a referência main esperada.')
    godot_head = contents[0]
    git(repo, 'bundle', 'verify', str(bundle))
    print(f'Backup local: {local_head[:12]} · Base Godot: {godot_head[:12]}')
    print('Branch original limpa; nenhuma modificação foi descartada.')
    if args.dry_run:
        print('Verificação concluída. Nenhum arquivo foi alterado.')
        return 0

    # Fetch a trusted signed-by-hash bundle: Git objects only, no network access.
    git(repo, 'fetch', '--no-tags', str(bundle), 'refs/heads/main')
    godot_head = git(repo, 'rev-parse', 'FETCH_HEAD')
    ensure_ancestry(repo, BASE_COMMIT, godot_head, 'Godot não descende da base prevista.')
    main_before = git(repo, 'rev-parse', 'refs/heads/main', check=False)
    if main_before:
        ensure_ancestry(repo, main_before, godot_head, 'A branch main possui commits exclusivos; interrompendo para não perder o histórico.')

    with tempfile.TemporaryDirectory(prefix='Home-Godot-Integration-') as root:
        staged = Path(root) / 'project'
        git(repo, 'worktree', 'add', '--detach', str(staged), godot_head)
        try:
            # Both histories become parents of a single merge commit. We start
            # from Godot's runnable tree and import curated local sources below.
            git(staged, '-c', f'user.name={author_name}', '-c', f'user.email={author_email}', 'merge', '--no-ff', '-s', 'ours', '-m', 'Integrate local Blender work and native Home engine', local_head)
            persisted = safe_archive_extract(repo, local_head, ['assets/blender/', 'docs/', 'tools/'], staged)
            imported = assets_from_local(repo, local_head, staged)
            generate_documentation(staged, local_head, godot_head, imported, persisted)
            git(staged, 'add', '-A')
            changed = git(staged, 'status', '--porcelain=v1')
            if changed:
                git(staged, '-c', f'user.name={author_name}', '-c', f'user.email={author_email}', 'commit', '-m', 'Preserve latest Blender sources, review notes and authored 3D assets')
            integrated = git(staged, 'rev-parse', 'HEAD')
            ensure_ancestry(repo, godot_head, integrated, 'Falha na união do histórico Godot.')
            ensure_ancestry(repo, local_head, integrated, 'Falha na união do backup local.')
            # Do not replace a dirty working tree, or a main that moved in between.
            assert_clean(repo)
            if git(repo, 'rev-parse', 'HEAD') != local_head or git(repo, 'branch', '--show-current') != branch:
                raise MigrationError('A pasta mudou durante a verificação.')
            if main_before and git(repo, 'rev-parse', 'refs/heads/main') != main_before:
                raise MigrationError('A branch main mudou durante a verificação.')
            # Preserve an easy-to-find immutable pointer even after switching.
            backup_ref = f'backup/pre-godot-{local_head[:12]}'
            git(repo, 'branch', backup_ref, local_head)
            git(repo, 'branch', '-f', 'main', integrated)
        finally:
            git(repo, 'worktree', 'remove', '--force', str(staged), check=False)
        git(repo, 'switch', 'main')
        assert_clean(repo)
        print('✅ Um único projeto Godot ativo na pasta existente.')
        print(f'Backup preservado: {backup_ref} · commit {local_head[:12]}')
        print(f'Assets importados: {len(imported)} · fontes/revisões: {len(persisted)}')
        print('Auditoria: docs/MIGRATION_AUDIT.md · Godot: project.godot')
        if args.push:
            print('Conferindo se é possível publicar sem sobrescrever o remoto…')
            fetch = run(['git', '-C', str(repo), 'fetch', 'origin', 'main'], check=False)
            if fetch.returncode:
                print('Aviso: o GitHub não respondeu; código local foi preservado. ' + fetch.stderr.strip())
                return 2
            remote_head = git(repo, 'rev-parse', 'refs/remotes/origin/main')
            ensure_ancestry(repo, remote_head, integrated, 'O remoto mudou. Push abortado para preservar alterações remotas.')
            result = run(['git', '-C', str(repo), 'push', 'origin', 'main'], check=False)
            if result.returncode:
                print('Aviso: push falhou; projeto local atualizado. ' + result.stderr.strip())
                return 2
            print('✅ Main enviada ao GitHub por fast-forward.')
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except MigrationError as exc:
        print('ERRO:', exc, file=sys.stderr)
        print(TEXT['failed'], file=sys.stderr)
        sys.exit(1)

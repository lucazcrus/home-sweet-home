#!/bin/bash
# Update the EXISTING Home checkout from the accompanying full Git bundle.
# Bash 3.2 compatible. No credentials, force pushes, resets, stashes or clones.
# Usage: ./update-home-macos.command [--verify-only] [existing-project-folder]
# Finder's supported entry point is a double-click (no arguments, folder picker).

set -euo pipefail

initial_argument_count=$#
verify_only=0
selected_directory=""
verification_directory=""
trash_directory=""
pause_on_exit=0

# Explicit terminal invocations with a path or --verify-only never wait for input.
# Finder opens a .command in Apple Terminal without arguments.
if [[ "$initial_argument_count" -eq 0 && -t 0 && "${TERM_PROGRAM:-}" == "Apple_Terminal" ]]; then
  pause_on_exit=1
fi

finish() {
  result=$?
  trap - EXIT
  # This is only our temporary object store, never the selected project.
  if [[ -n "$verification_directory" && -d "$verification_directory" ]]; then
    rm -rf "$verification_directory" || true
  fi
  if [[ "$pause_on_exit" -eq 1 ]]; then
    printf '\nPressione Enter para fechar esta janela.\n'
    IFS= read -r ignored_reply || true
  fi
  exit "$result"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

stop() {
  printf '\nNão foi possível continuar: %s\n' "$1" >&2
  exit "${2:-1}"
}

usage() {
  printf 'Uso: %s [--verify-only] [pasta-existente-do-projeto]\n' "${0##*/}"
  printf 'Sem argumentos, abre um seletor para escolher a pasta existente.\n'
  printf -- '--verify-only verifica o pacote e a atualização sem alterar a pasta ou enviar ao GitHub.\n'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --verify-only) verify_only=1 ;;
    --help|-h) usage; exit 0 ;;
    --)
      shift
      [[ $# -eq 1 && -z "$selected_directory" ]] || stop 'Informe uma única pasta de projeto.' 2
      selected_directory=$1
      shift
      break
      ;;
    -*) usage; stop 'Opção desconhecida.' 2 ;;
    *)
      [[ -z "$selected_directory" ]] || stop 'Informe uma única pasta de projeto.' 2
      selected_directory=$1
      ;;
  esac
  shift
done

[[ "$verify_only" -eq 0 ]] || pause_on_exit=0
command -v git >/dev/null 2>&1 || stop 'O Git precisa estar instalado no Mac.' 10
command -v shasum >/dev/null 2>&1 || stop 'O utilitário shasum não está disponível neste Mac.' 10

# A user's shell may carry repository-location variables from another task.
# Clear only process-local location overrides; authentication/config are untouched.
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE
export GIT_OPTIONAL_LOCKS=0

script_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
bundle_path="$script_directory/Home-source.bundle"
checksum_path="$script_directory/Home-source.bundle.sha256"
[[ -f "$bundle_path" && -f "$checksum_path" ]] || stop 'Mantenha este arquivo ao lado de Home-source.bundle e Home-source.bundle.sha256, extraídos do mesmo ZIP.' 10

printf 'Home · atualização da pasta existente\n\n'
printf '1/5 · Conferindo a integridade do pacote...\n'
checksum_line=""
IFS= read -r checksum_line < "$checksum_path" || true
if [[ "$checksum_line" =~ ^([a-fA-F0-9]{64})[[:space:]]+\*?Home-source\.bundle$ ]]; then
  expected_checksum="$(printf '%s' "${BASH_REMATCH[1]}" | tr '[:upper:]' '[:lower:]')"
else
  stop 'O arquivo de verificação não tem o formato esperado. Extraia novamente o ZIP completo.' 11
fi
actual_checksum="$(shasum -a 256 "$bundle_path")" || stop 'Não foi possível ler o pacote de código.' 11
actual_checksum=${actual_checksum%% *}
[[ "$actual_checksum" == "$expected_checksum" ]] || stop 'A verificação SHA-256 falhou. O pacote pode estar incompleto; nada foi alterado no projeto.' 11

if [[ -z "$selected_directory" ]]; then
  command -v osascript >/dev/null 2>&1 || stop 'Informe o caminho da pasta existente como argumento.' 12
  if ! selected_directory="$(osascript -e 'POSIX path of (choose folder with prompt "Escolha a pasta existente home-sweet-home. Nenhuma cópia nova será criada.")' 2>/dev/null)"; then
    printf '\nSeleção cancelada. Nenhum arquivo do projeto foi alterado.\n'
    exit 130
  fi
fi
[[ -d "$selected_directory" ]] || stop 'A pasta selecionada não existe.' 12
project_directory="$(cd "$selected_directory" && pwd -P)" || stop 'Não foi possível acessar a pasta escolhida.' 12
case "$project_directory" in
  *$'\n'*|*$'\r'*) stop 'Escolha uma pasta cujo caminho não contenha quebras de linha.' 12 ;;
esac
git_root="$(git -C "$project_directory" rev-parse --show-toplevel 2>/dev/null)" || stop 'A pasta escolhida não é um projeto Git existente.' 12
git_root="$(cd "$git_root" && pwd -P)"
[[ "$project_directory" == "$git_root" ]] || stop 'Selecione a raiz do projeto Git, não uma subpasta.' 12

is_home_origin() {
  case "$1" in
    https://github.com/lucazcrus/home-sweet-home|https://github.com/lucazcrus/home-sweet-home.git|https://github.com/lucazcrus/home-sweet-home/|https://github.com/lucazcrus/home-sweet-home.git/|git@github.com:lucazcrus/home-sweet-home|git@github.com:lucazcrus/home-sweet-home.git|ssh://git@github.com/lucazcrus/home-sweet-home|ssh://git@github.com/lucazcrus/home-sweet-home.git|ssh://git@github.com:22/lucazcrus/home-sweet-home|ssh://git@github.com:22/lucazcrus/home-sweet-home.git)
      return 0 ;;
    *) return 1 ;;
  esac
}

check_origin() {
  fetch_urls="$(git -C "$project_directory" remote get-url --all origin 2>/dev/null)" || stop 'O projeto não possui o remote origin esperado.' 13
  push_urls="$(git -C "$project_directory" remote get-url --push --all origin 2>/dev/null)" || stop 'Não foi possível verificar o destino de envio do projeto.' 13
  while IFS= read -r remote_url; do
    is_home_origin "$remote_url" || stop 'O origin aponta para outro destino. Este atualizador só aceita lucazcrus/home-sweet-home no GitHub.' 13
  done <<< "$fetch_urls"
  while IFS= read -r remote_url; do
    is_home_origin "$remote_url" || stop 'O destino de push aponta para outro repositório. Nenhuma configuração foi alterada.' 13
  done <<< "$push_urls"
  mirror_setting="$(git -C "$project_directory" config --bool --get remote.origin.mirror || true)"
  [[ "$mirror_setting" != "true" ]] || stop 'O origin está configurado como espelho. Esse modo não é aceito pelo atualizador.' 13
}

check_clean() {
  tree_status="$(git -C "$project_directory" status --porcelain=v1 --untracked-files=all --ignore-submodules=none)" || stop 'Não foi possível verificar as alterações locais.' 14
  if [[ -n "$tree_status" ]]; then
    printf '\nA pasta contém alterações ou arquivos ainda não registrados no Git:\n' >&2
    git -C "$project_directory" status --short --untracked-files=normal >&2
    stop 'Preserve e resolva essas alterações antes de executar novamente. Nenhum reset, stash ou descarte será feito.' 14
  fi
  for operation in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-apply rebase-merge BISECT_LOG; do
    operation_path="$(git -C "$project_directory" rev-parse --git-path "$operation")"
    case "$operation_path" in /*) ;; *) operation_path="$project_directory/$operation_path" ;; esac
    [[ ! -e "$operation_path" ]] || stop 'Existe uma operação Git em andamento. Conclua-a antes da atualização.' 14
  done
}

printf '2/5 · Conferindo o projeto e preservando suas alterações...\n'
check_origin
check_clean
original_head="$(git -C "$project_directory" rev-parse --verify 'HEAD^{commit}')" || stop 'O projeto ainda não possui um commit válido.' 15
original_main="$(git -C "$project_directory" rev-parse --verify refs/heads/main 2>/dev/null || true)"

verification_directory="$(mktemp -d "${TMPDIR:-/tmp}/Home-verify.XXXXXX")" || stop 'Não foi possível criar a área temporária de verificação.' 16
verification_objects="$verification_directory/objects"
mkdir -p "$verification_objects/info"
existing_objects="$(git -C "$project_directory" rev-parse --git-path objects)"
case "$existing_objects" in /*) ;; *) existing_objects="$project_directory/$existing_objects" ;; esac
existing_objects="$(cd "$existing_objects" && pwd -P)"
printf '%s\n' "$existing_objects" > "$verification_objects/info/alternates"

# Verification imports objects only into a temporary object store. Ancestry is
# proved before FETCH_HEAD, branches, the index or working files are changed.
if ! git -C "$project_directory" bundle verify "$bundle_path" > "$verification_directory/bundle.log" 2>&1; then
  cat "$verification_directory/bundle.log" >&2
  stop 'O bundle não é válido para este projeto. A pasta continua intacta.' 16
fi
bundle_reference="$(git bundle list-heads "$bundle_path" refs/heads/main)" || stop 'Não foi possível ler a referência principal do pacote.' 16
case "$bundle_reference" in *$'\n'*) stop 'O pacote possui referências principais ambíguas.' 16 ;; esac
bundle_head=""
bundle_ref=""
bundle_extra=""
IFS=' ' read -r bundle_head bundle_ref bundle_extra <<< "$bundle_reference"
[[ "$bundle_ref" == "refs/heads/main" && -z "$bundle_extra" ]] || stop 'O pacote não contém uma única branch main válida.' 16
[[ "$bundle_head" =~ ^([a-f0-9]{40}|[a-f0-9]{64})$ ]] || stop 'A identificação do commit principal é inválida.' 16
if ! GIT_OBJECT_DIRECTORY="$verification_objects" git -C "$project_directory" bundle unbundle "$bundle_path" > "$verification_directory/objects.log" 2>&1; then
  cat "$verification_directory/objects.log" >&2
  stop 'Não foi possível verificar os objetos do pacote. A pasta continua intacta.' 16
fi
bundle_type="$(GIT_OBJECT_DIRECTORY="$verification_objects" git -C "$project_directory" cat-file -t "$bundle_head")"
[[ "$bundle_type" == "commit" ]] || stop 'A referência principal não aponta para um commit.' 16

printf '3/5 · Conferindo o histórico antes de mudar qualquer arquivo...\n'
if ! GIT_OBJECT_DIRECTORY="$verification_objects" git -C "$project_directory" merge-base --is-ancestor "$original_head" "$bundle_head"; then
  stop 'O HEAD local contém commits que este pacote não inclui. A atualização foi interrompida para preservar seu trabalho.' 15
fi
if [[ -n "$original_main" ]] && ! GIT_OBJECT_DIRECTORY="$verification_objects" git -C "$project_directory" merge-base --is-ancestor "$original_main" "$bundle_head"; then
  stop 'A main local contém commits que este pacote não inclui. A atualização foi interrompida para preservar seu trabalho.' 15
fi

printf 'Projeto verificado: %s\n' "$project_directory"
printf 'Commit do pacote: %s\n' "$bundle_head"
if [[ "$verify_only" -eq 1 ]]; then
  printf '\nVerificação concluída. A pasta, as branches e o GitHub não foram alterados.\n'
  exit 0
fi

check_snapshot() {
  check_origin
  check_clean
  current_head="$(git -C "$project_directory" rev-parse --verify 'HEAD^{commit}')"
  current_main="$(git -C "$project_directory" rev-parse --verify refs/heads/main 2>/dev/null || true)"
  [[ "$current_head" == "$original_head" && "$current_main" == "$original_main" ]] || stop 'O projeto mudou durante a verificação. Execute novamente para conferir o novo estado.' 17
}

printf '4/5 · Atualizando esta mesma pasta por fast-forward...\n'
check_snapshot
git -C "$project_directory" fetch --no-tags --no-recurse-submodules "$bundle_path" refs/heads/main
fetched_head="$(git -C "$project_directory" rev-parse --verify 'FETCH_HEAD^{commit}')"
[[ "$fetched_head" == "$bundle_head" ]] || stop 'O commit recebido difere do pacote verificado. Nenhum arquivo de trabalho foi alterado.' 17
check_snapshot
if [[ -n "$original_main" ]]; then
  git -C "$project_directory" switch --no-overwrite-ignore --no-recurse-submodules main
else
  git -C "$project_directory" switch --no-overwrite-ignore --no-recurse-submodules --no-track -c main "$original_head"
fi
git -C "$project_directory" merge --ff-only --no-autostash --no-overwrite-ignore "$bundle_head"
updated_head="$(git -C "$project_directory" rev-parse --verify HEAD)"
[[ "$updated_head" == "$bundle_head" ]] || stop 'O histórico mudou durante a atualização. O envio foi interrompido; nenhum push forçado será feito.' 17

exclude_generated_cache() {
  cache_directory=$1
  if [[ ! -e "$cache_directory/.gdignore" && ! -L "$cache_directory/.gdignore" ]]; then
    if printf '# Generated cache excluded from Godot import.\n' > "$cache_directory/.gdignore"; then
      printf 'Cache mantido e excluído da importação do Godot: %s\n' "${cache_directory##*/}"
    else
      printf 'Aviso: revise manualmente o cache %s; a atualização do código foi concluída.\n' "$cache_directory" >&2
    fi
  else
    printf 'Cache mantido com sua exclusão existente: %s\n' "${cache_directory##*/}"
  fi
}

retire_generated_cache() {
  cache_name=$1
  cache_directory="$project_directory/$cache_name"
  [[ -d "$cache_directory" && ! -L "$cache_directory" ]] || return 0
  tracked_cache="$(git -C "$project_directory" ls-files -- "$cache_name")"
  [[ -z "$tracked_cache" ]] || return 0
  if [[ -z "$trash_directory" && -n "${HOME:-}" && -d "$HOME/.Trash" && -w "$HOME/.Trash" ]]; then
    trash_directory="$(mktemp -d "$HOME/.Trash/Home-generated-XXXXXX" 2>/dev/null || true)"
  fi
  if [[ -n "$trash_directory" ]] && mv "$cache_directory" "$trash_directory/$cache_name"; then
    printf 'Cache antigo movido para a Lixeira: %s\n' "$cache_name"
  elif [[ "$cache_name" == "godot" ]]; then
    # Its only content is .godot/.DS_Store, which Godot already ignores. Adding
    # a new sentinel here would leave an untracked file in the cleaned project.
    printf 'Lixeira indisponível: o cache antigo godot/.godot foi preservado; ele já é ignorado pelo Godot.\n'
  else
    exclude_generated_cache "$cache_directory"
  fi
}

# Only known generated web caches are moved, reversibly, after the update.
# .vercel, credentials, symlinks and unrelated ignored files are never touched.
retire_generated_cache node_modules
retire_generated_cache dist
old_godot_directory="$project_directory/godot"
if [[ -d "$old_godot_directory" && ! -L "$old_godot_directory" ]]; then
  old_directory_is_cache=1
  for old_entry in "$old_godot_directory"/* "$old_godot_directory"/.[!.]* "$old_godot_directory"/..?*; do
    [[ -e "$old_entry" || -L "$old_entry" ]] || continue
    case "${old_entry##*/}" in
      .godot) [[ -d "$old_entry" && ! -L "$old_entry" ]] || old_directory_is_cache=0 ;;
      .DS_Store) [[ -f "$old_entry" && ! -L "$old_entry" ]] || old_directory_is_cache=0 ;;
      *) old_directory_is_cache=0 ;;
    esac
  done
  if [[ "$old_directory_is_cache" -eq 1 ]]; then
    retire_generated_cache godot
  else
    printf 'A antiga subpasta godot contém outros arquivos e foi preservada para sua revisão.\n'
  fi
fi

if [[ "$original_head" == "$bundle_head" && "$original_main" == "$bundle_head" ]]; then
  printf '\nA pasta já estava no commit deste pacote.\n'
else
  printf '\nPasta local atualizada. O projeto Godot fica na raiz desta mesma pasta.\n'
fi
printf '5/5 · Enviando a main ao GitHub com o acesso do seu Mac...\n'
if git -C "$project_directory" push origin main; then
  printf '\nConcluído: a pasta local e a main no GitHub estão atualizadas.\n'
  printf 'Abra project.godot nesta mesma pasta para continuar.\n'
else
  push_status=$?
  printf '\nA pasta local já foi atualizada, mas o GitHub recusou ou não concluiu o envio.\n' >&2
  printf 'O acesso/configuração do Git não foi alterado por este atualizador.\n' >&2
  printf 'Depois de resolver o erro mostrado pelo Git, tente novamente:\n\n' >&2
  printf 'git -C %q push origin main\n' "$project_directory" >&2
  printf '\nSe o Git indicar históricos divergentes, preserve os commits e peça uma revisão.\n' >&2
  exit "$push_status"
fi

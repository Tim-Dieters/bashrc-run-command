# backend functions
ensure_project_name() {
  if [[ ! -f .my-nano-config ]]; then
    read -p "Enter a project name: " pname
    if [[ -z "$pname" ]]; then
      echo "Project name cannot be empty. Aborting." >&2
      return 1
    fi
    echo "$pname" > .my-nano-config
    echo "Saved project name to .my-nano-config: '$pname'" >&2
  fi
  project_naam=$(<.my-nano-config)
  echo "$project_naam"
}

cleanup_symfony_server_state() {
  # Ask Symfony to stop known servers first
  symfony local:server:stop --all >/dev/null 2>&1 || true

  # Try to terminate any php-cgi workers that Symfony still says are running
  local status_output
  status_output="$(symfony local:server:status 2>/dev/null || true)"
  local pids
  pids="$(printf "%s\n" "$status_output" | sed -n 's/^[[:space:]]*PID \([0-9]\+\):.*/\1/p')"

  if [[ -n "$pids" ]]; then
    while IFS= read -r pid; do
      [[ -n "$pid" ]] || continue
      taskkill //PID "$pid" //T //F >/dev/null 2>&1 || true
    done <<< "$pids"
  fi

  # Some windows workers are sometimes not listed for some reason in the status so stop any leftover php-cgi
  taskkill //IM php-cgi.exe //T //F >/dev/null 2>&1 || true

  # Remove stale pid files for the current project directory only
  local win_dir
  win_dir="$(pwd -W 2>/dev/null || pwd)"
  win_dir="${win_dir//\//\\}"
  local escaped_win_dir
  escaped_win_dir="${win_dir//\\/\\\\}"

  local pid_file
  while IFS= read -r -d '' pid_file; do
    [[ -f "$pid_file" ]] || continue
    if grep -Fq "\"dir\": \"$escaped_win_dir\"" "$pid_file"; then
      rm -f "$pid_file"
    fi
  done < <(find "$HOME/.symfony5/var" -type f -name '*.pid' -print0 2>/dev/null)
}

run_symfony() {
  change_dir_if_needed "$1"

  if ! check_docker; then
    return 1
  fi

  project_naam=$(ensure_project_name) || return 1

  docker-compose -p "$project_naam" down
  docker-compose -p "$project_naam" up -d

  echo "Waiting for Docker services to start..."
  sleep 2

  open_browser "http://localhost:8025"
  open_browser "http://localhost:8080/index.php?route=/database/structure&db=app"
  open_browser "http://localhost:8000/_profiler"

  cleanup_symfony_server_state
  symfony serve
}

stop_symfony() {
  change_dir_if_needed "$1"

  project_naam=$(ensure_project_name) || return 1

  cleanup_symfony_server_state
  docker-compose -p "$project_naam" down
  echo "Stopped"
}

create_symfony_project() {
  local project_name
  project_name=$(get_project_name "Enter project name") || return 1

  echo "  Creating Symfony project: $project_name"
  echo ""

  symfony new "$project_name" --webapp

  if [[ $? -eq 0 ]]; then
    echo "Symfony project created successfully!"
    cd "$project_name" || return 1

    echo "$project_name" > .my-nano-config

    echo "Setting up Docker configuration..."

    rm -rf compose.override.yaml

    local base_url="https://raw.githubusercontent.com/Tim-Dieters/bashrc-run-command/refs/heads/main/templates"
    download_github_file "$base_url/compose.override.yaml" "compose.override.yaml" || return 1

    update_env_variable ".env" "DATABASE_URL" "mysql://root:rootpass@127.0.0.1:3306/app" || return 1

    echo ""
    echo "✓ Project setup complete!"
    echo "Starting dev server..."
    echo ""

    run backend
  else
    echo "Error: Failed to create Symfony project." >&2
    return 1
  fi
}

# frontend functions
run_npm() {
  change_dir_if_needed "$1"

  local dev_args=()
  if [[ "$NO_BROWSER" != "1" ]]; then
    dev_args=(-- --open)
  fi

  local check_install=1 check_build=1 dev_status

  while true; do
    run_dev_server "${dev_args[@]}"
    dev_status=$?

    if [[ $dev_status -eq 43 ]]; then
      echo ""
      confirm_action "Run npm install?" || return 1
      npm install || return
      check_install=0
    elif [[ $dev_status -eq 42 ]]; then
      echo ""
      confirm_action "Run npm build?" || return 1
      npm run build || return
      check_build=0
    else
      return "$dev_status"
    fi
  done
}

run_dev_server() {
  local missing_build="Failed to resolve entry for package"
  missing_build+="|(Cannot find (module|package)|Failed to resolve import|Does the file exist|ENOENT|ERR_MODULE_NOT_FOUND).*[/\\\\](dist|build)([/\\\\\"']|$)"
  missing_build+="|([Rr]un|[Ff]irst).{0,10}(npm|yarn|pnpm) (run )?build"
  local bare_name="(@[^/'\"]+/)?[^@./\\\\:'\"][^/\\\\:'\"]*"
  local missing_install="is not recognized as an internal or external command"
  missing_install+="|sh: .*: (command )?not found"
  missing_install+="|(Cannot find (module|package)|Failed to resolve import) ['\"]${bare_name}['\"]"
  missing_install+="|dependencies are imported but could not be resolved"
  local color_code=$'\e\\[[0-9;]*m'
  local pid_file
  pid_file=$(mktemp)

  {
    echo "$BASHPID" > "$pid_file"
    FORCE_COLOR=1 exec npm run dev "$@" 2>&1
  } | {
    while IFS= read -r line || [[ -n "$line" ]]; do
      printf '%s\n' "$line"

      plain="$line"
      while [[ "$plain" =~ $color_code ]]; do
        plain="${plain//"${BASH_REMATCH[0]}"/}"
      done

      local problem=0
      if [[ $check_build -eq 1 && "$plain" =~ $missing_build ]]; then
        problem=42
      elif [[ $check_install -eq 1 && "$plain" =~ $missing_install ]]; then
        problem=43
      fi

      if [[ $problem -ne 0 ]]; then
        while IFS= read -r -t 1 line; do
          printf '%s\n' "$line"
        done
        stop_process_tree "$(<"$pid_file")"
        exit "$problem"
      fi
    done
  }

  local status=(${PIPESTATUS[@]})
  rm -f "$pid_file"

  if [[ ${status[1]} -eq 42 || ${status[1]} -eq 43 ]]; then
    return "${status[1]}"
  fi
  return "${status[0]}"
}

stop_process_tree() {
  local pid="$1"

  local winpid
  winpid=$(cat "/proc/$pid/winpid" 2>/dev/null)

  if [[ -n "$winpid" ]] && command -v taskkill >/dev/null 2>&1; then
    MSYS_NO_PATHCONV=1 taskkill /T /F /PID "$winpid" >/dev/null 2>&1
  else
    local child
    for child in $(pgrep -P "$pid" 2>/dev/null); do
      stop_process_tree "$child"
    done
    kill "$pid" 2>/dev/null
  fi
}

create_vite_project() {
  local project_name
  project_name=$(get_project_name "Enter project name") || return 1

  echo "Creating Vite + React + TypeScript project: $project_name"
  echo ""
  echo "========================================================================================================================"
  echo -e "\033[0;33mVite may ask you to preform additional steps during setup, we reccommend skipping them to avoid issues with our process.\033[0m"
  echo "The installation will continue automatically in 5 seconds."
  echo "========================================================================================================================"
  sleep 5

  npm create vite@latest "$project_name" -- --template react-ts

  if [[ $? -eq 0 ]]; then
    echo "Project created successfully!"
    cd "$project_name" || return 1
    
    echo "Removing default Vite files..."
    rm -rf public/
    rm -rf src/
    rm -f vite.config.ts
    rm -f index.html
    rm -f .env

    echo "Downloading custom template files from GitHub..."
    local base_url="https://raw.githubusercontent.com/Tim-Dieters/bashrc-run-command/refs/heads/main/templates/frontend-template"
    
    # Create directories
    mkdir -p src/Pages/Main
    mkdir -p src/Redux/Api/TestCall
    mkdir -p src/Redux/Slices
    mkdir -p public
    
    # Download root files
    download_github_file "$base_url/.env" ".env" || return 1
    download_github_file "$base_url/index.html" "index.html" || return 1
    download_github_file "$base_url/vite.config.ts" "vite.config.ts" || return 1
    
    # Download src files
    download_github_file "$base_url/src/main.tsx" "src/main.tsx" || return 1
    download_github_file "$base_url/src/App.tsx" "src/App.tsx" || return 1
    download_github_file "$base_url/src/index.css" "src/index.css" || return 1
    download_github_file "$base_url/src/vite-env.d.ts" "src/vite-env.d.ts" || return 1
    
    # Download Pages
    download_github_file "$base_url/src/Pages/PageWrapper.tsx" "src/Pages/PageWrapper.tsx" || return 1
    download_github_file "$base_url/src/Pages/Main/MainPage.tsx" "src/Pages/Main/MainPage.tsx" || return 1
    download_github_file "$base_url/src/Pages/Main/Page404.tsx" "src/Pages/Main/Page404.tsx" || return 1
    
    # Download Redux files
    download_github_file "$base_url/src/Redux/Store.ts" "src/Redux/Store.ts" || return 1
    download_github_file "$base_url/src/Redux/Api/Api.ts" "src/Redux/Api/Api.ts" || return 1
    download_github_file "$base_url/src/Redux/Api/TestCall/TestCall.ts" "src/Redux/Api/TestCall/TestCall.ts" || return 1
    download_github_file "$base_url/src/Redux/Api/TestCall/Types.ts" "src/Redux/Api/TestCall/Types.ts" || return 1
    download_github_file "$base_url/src/Redux/Slices/Test.ts" "src/Redux/Slices/Test.ts" || return 1
    
    # Download public files
    download_github_file "$base_url/public/_redirects" "public/_redirects" || return 1
    download_github_file "$base_url/public/robots.txt" "public/robots.txt" || return 1
    
    echo "Template files downloaded successfully!"
    
    echo "Installing dependencies..."
    npm install tailwindcss @tailwindcss/vite
    npm install framer-motion
    npm install react-redux @reduxjs/toolkit
    npm install react-router-dom
    
    echo ""
    echo "✓ Project setup complete!"
    echo "Starting dev server..."
    echo ""
    run_npm
  else
    echo "Error: Failed to create project." >&2
    return 1
  fi
}

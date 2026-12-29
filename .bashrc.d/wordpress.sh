# WordPress functions
run_wordpress() {
  change_dir_if_needed "$1"

  if ! check_docker; then
    return 1
  fi

  docker compose up -d

  if [[ "$NO_BROWSER" != "1" ]]; then
    open_browser "http://localhost:8080"
    open_browser "http://localhost:8080/wp-admin"
  fi
}

stop_wordpress() {
  change_dir_if_needed "$1"
  docker compose down
}
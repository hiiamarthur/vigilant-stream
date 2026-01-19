defmodule ProcessorWeb.Router do
  use Phoenix.Router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :put_root_layout, {ProcessorWeb.Layouts, :root}
  end

  scope "/", ProcessorWeb do
    pipe_through :browser

    # Root route for testing
    get "/", PageController, :index

    # Dashboard routes (both correct and misspelled)
    get "/dashboard", DashboardController, :index
    get "/dasboard", DashboardController, :index  # Handle the misspelled version
  end
end

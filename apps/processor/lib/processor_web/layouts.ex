defmodule ProcessorWeb.Layouts do
  @moduledoc """
  This module contains different layouts used by your application.
  """

  use Phoenix.Component

  def root(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8"/>
        <meta http-equiv="X-UA-Compatible" content="IE=edge"/>
        <meta name="viewport" content="width=device-width, initial-scale=1.0"/>
        <title>VigilantStream Risk Monitor</title>
        <script src="https://cdn.tailwindcss.com"></script>
        <script defer phx-track-static type="text/javascript" src="https://unpkg.com/phoenix@1.7.0/priv/static/phoenix.js"></script>
        <script defer phx-track-static type="text/javascript" src="https://unpkg.com/phoenix_live_view@0.18.0/priv/static/phoenix_live_view.js"></script>
        <script>
          let liveSocket = new window.LiveView.LiveSocket("/live", window.Phoenix.Socket)
          liveSocket.connect()
        </script>
      </head>
      <body class="bg-gray-100">
        <%= @inner_content %>
      </body>
    </html>
    """
  end
end
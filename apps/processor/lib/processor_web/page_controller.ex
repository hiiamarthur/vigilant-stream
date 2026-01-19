defmodule ProcessorWeb.PageController do
  use Phoenix.Controller, namespace: ProcessorWeb

  def index(conn, _params) do
    html(conn, """
    <html>
    <head><title>VigilantStream Processor</title></head>
    <body>
      <h1>🛡️ VigilantStream Processor</h1>
      <p>Enhanced processor is running with fault tolerance and back pressure!</p>
      <p><a href="/dashboard">Go to Dashboard</a></p>
      <p><a href="/dasboard">Go to Dashboard (misspelled route)</a></p>
    </body>
    </html>
    """)
  end
end
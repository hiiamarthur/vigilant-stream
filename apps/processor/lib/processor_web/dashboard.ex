defmodule ProcessorWeb.Dashboard do
  use Phoenix.LiveView

  def mount(_params, _session, socket) do
    if connected?(socket), do: Phoenix.PubSub.subscribe(Processor.PubSub, "risk_signals")
    {:ok, assign(socket, events: [])}
  end

  def handle_info({:risk_signal, data}, socket) do
    new_events = [data | socket.assigns.events] |> Enum.take(10)
    {:noreply, assign(socket, :events, new_events)}
  end



  def render(assigns) do
    ~H"""
    <div class="p-8">
      <h1 class="text-2xl font-bold mb-4">🛡️ VigilantStream Real-Time Risk Monitor</h1>
      <div class="grid gap-2">
        <%= for event <- @events do %>
          <div class={"p-4 rounded border-l-4 #{if Map.get(event, "risk_score", 0) > 80, do: "bg-red-100 border-red-500", else: "bg-green-100 border-green-500"}"}>
            <strong>IP:</strong> <%= Map.get(event, "ip", "N/A") %> |
            <strong>Risk Score:</strong> <%= Map.get(event, "risk_score", 0) %> |
            <strong>Risk Level:</strong> <%= Map.get(event, "risk_level", "N/A") %> |
            <strong>Region:</strong> <%= Map.get(event, "region", "N/A") %>
          </div>
        <% end %>
      </div>
      <%= if @events == [] do %>
        <div class="mt-4 text-gray-500">No risk signals received yet. Waiting for events...</div>
      <% end %>
    </div>
    """
  end
end

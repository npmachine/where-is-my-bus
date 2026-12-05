class RouteStopReorder
  def self.call(route, route_stop_id, offset)
    route.with_lock do
      stops = route.route_stops.to_a
      index = stops.index { |stop| stop.id.to_s == route_stop_id }
      raise ActiveRecord::RecordNotFound if index.nil?
      next :running if route.trips.active.exists?

      neighbor_index = index + offset
      next :unchanged unless neighbor_index.between?(0, stops.size - 1)

      stop = stops[index]
      neighbor = stops[neighbor_index]
      sequence = stop.sequence
      neighbor_sequence = neighbor.sequence

      # 정차 순서는 양수이므로 임시 음수로 옮겨 순서의 유니크 제약을 지킨다.
      stop.update_column(:sequence, -sequence)
      neighbor.update!(sequence: sequence)
      stop.update!(sequence: neighbor_sequence)
      :moved
    end
  end
end

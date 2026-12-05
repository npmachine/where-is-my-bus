require "test_helper"

class Admin::RouteStopsControllerTest < ActionDispatch::IntegrationTest
  setup do
    stub_traccar_credentials(TraccarRouteStopLink)
    sign_in_as(users(:operator))
  end

  test "create adds the stop to the route and links its geofence to the route's group" do
    route = routes(:one)
    link = stub_request(:post, "#{TRACCAR_API}/api/permissions")
      .with(body: { groupId: route.traccar_group_id, geofenceId: stops(:school).traccar_geofence_id }.to_json)
      .to_return(status: 204, body: "")

    assert_difference -> { route.route_stops.count }, 1 do
      post admin_route_route_stops_path(route), params: { stop_id: stops(:school).id, sequence: 4 }
    end

    assert_redirected_to admin_route_path(route)
    assert_requested link
  end

  test "create reports the Traccar failure and adds nothing" do
    stub_request(:post, "#{TRACCAR_API}/api/permissions").to_return(status: 500, body: "boom")

    assert_no_difference -> { RouteStop.count } do
      post admin_route_route_stops_path(routes(:one)), params: { stop_id: stops(:school).id, sequence: 4 }
    end

    assert_redirected_to admin_route_path(routes(:one))
    assert_match(/추가할 수 없습니다/, flash[:alert])
  end

  test "create rejects a duplicate sequence" do
    assert_no_difference -> { RouteStop.count } do
      post admin_route_route_stops_path(routes(:one)), params: { stop_id: stops(:school).id, sequence: 1 }
    end

    assert_match(/추가할 수 없습니다/, flash[:alert])
  end

  test "create rejects a missing stop" do
    assert_no_difference -> { RouteStop.count } do
      post admin_route_route_stops_path(routes(:one)), params: { sequence: 4 }
    end

    assert_match(/추가할 수 없습니다/, flash[:alert])
  end

  test "destroy removes the stop from the route and unlinks the geofence" do
    route_stop = route_stops(:two_school)
    unlink = stub_request(:delete, "#{TRACCAR_API}/api/permissions").to_return(status: 204, body: "")

    assert_difference -> { RouteStop.count }, -1 do
      delete admin_route_route_stop_path(route_stop.route, route_stop)
    end

    assert_redirected_to admin_route_path(route_stop.route)
    assert_requested unlink
  end

  test "moves a stop up or down by one place, including gaps in sequence numbers" do
    route = routes(:two)
    stop = route_stops(:two_hospital)
    route_stops(:two_school).update!(sequence: 10)

    assert_no_difference -> { RouteStop.count } do
      patch move_admin_route_route_stop_path(route, stop), params: { direction: "down" }
    end

    assert_response :see_other
    assert_redirected_to admin_route_path(route)
    assert_equal [ stops(:terminal).id, stops(:school).id, stops(:hospital).id ], route.route_stops.pluck(:stop_id)
    assert_equal [ 1, 2, 10 ], route.route_stops.pluck(:sequence)

    patch move_admin_route_route_stop_path(route, stop), params: { direction: "up" }

    assert_equal [ stops(:terminal).id, stops(:hospital).id, stops(:school).id ], route.route_stops.pluck(:stop_id)
    assert_not_requested :any, %r{traccar.test}
  end

  test "does not move the first or last stop past the ends of the route" do
    route = routes(:two)
    assert_no_changes -> { route.route_stops.pluck(:id, :sequence) } do
      patch move_admin_route_route_stop_path(route, route_stops(:two_terminal)), params: { direction: "up" }
      assert_redirected_to admin_route_path(route)

      patch move_admin_route_route_stop_path(route, route_stops(:two_school)), params: { direction: "down" }
      assert_redirected_to admin_route_path(route)
    end
  end

  test "does not reorder stops on a route with an active trip" do
    route = routes(:one)
    assert_no_changes -> { route.route_stops.pluck(:id, :sequence) } do
      patch move_admin_route_route_stop_path(route, route_stops(:one_market)), params: { direction: "up" }
    end

    assert_redirected_to admin_route_path(route)
    assert_match(/운행 중/, flash[:alert])
  end

  test "rejects moving a stop from another route or in an unknown direction" do
    route = routes(:two)
    assert_no_changes -> { route.route_stops.pluck(:id, :sequence) } do
      patch move_admin_route_route_stop_path(route, route_stops(:one_market)), params: { direction: "up" }
      assert_response :not_found

      patch move_admin_route_route_stop_path(route, route_stops(:two_hospital)), params: { direction: "sideways" }
      assert_response :bad_request
    end
  end

  test "shows move controls only for directions available on an idle route" do
    route = routes(:two)
    get admin_route_path(route)

    assert_select "form[action='#{move_admin_route_route_stop_path(route, route_stops(:two_terminal))}']" do
      assert_select "input[name='direction'][value='down']", count: 1
      assert_select "input[name='direction'][value='up']", count: 0
    end

    get admin_route_path(routes(:one))

    assert_select "input[name='direction']", count: 0
    assert_select "p", text: /운행 중에는 정차 순서를/
  end
end

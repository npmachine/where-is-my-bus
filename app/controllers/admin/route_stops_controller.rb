module Admin
  # 노선의 정류장 추가·제거와 정차 순서 변경을 처리한다.
  class RouteStopsController < BaseController
    MOVE_OFFSETS = { "up" => -1, "down" => 1 }.freeze

    before_action :set_route

    def create
      result = RouteStopRegistration.create(route: @route, stop: Stop.find_by(id: params[:stop_id]), sequence: params[:sequence])
      if result.success?
        redirect_to admin_route_path(@route), notice: "정류장을 노선에 추가했습니다."
      else
        redirect_to admin_route_path(@route), alert: "추가할 수 없습니다: #{result.error}"
      end
    end

    def destroy
      result = RouteStopRegistration.destroy(@route.route_stops.find(params[:id]))
      if result.success?
        redirect_to admin_route_path(@route), notice: "정류장을 노선에서 제거했습니다.", status: :see_other
      else
        redirect_to admin_route_path(@route), alert: "제거할 수 없습니다: #{result.error}", status: :see_other
      end
    end

    def move
      offset = MOVE_OFFSETS.fetch(params.expect(:direction)) { raise ActionController::BadRequest }

      case RouteStopReorder.call(@route, params[:id], offset)
      when :moved
        redirect_to admin_route_path(@route), notice: "정차 순서를 변경했습니다.", status: :see_other
      when :running
        redirect_to admin_route_path(@route), alert: "운행 중에는 정차 순서를 변경할 수 없습니다.", status: :see_other
      else
        redirect_to admin_route_path(@route), alert: "정류장을 더 옮길 수 없습니다.", status: :see_other
      end
    end

    private

    def set_route
      @route = Route.find(params[:route_id])
    end
  end
end

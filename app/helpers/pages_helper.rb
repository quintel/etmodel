module PagesHelper
  # Public: Determines if the "Releases" banner should be shown
  # in staging and production environments.
  def show_releases_banner?
    if Settings.releases_cutoff
      Date.today < Settings.releases_cutoff
    else
      Rails.env.development?
    end
  end

  # Public: Returns if the active scenario is using a non-standard (non-decade)
  # year.
  #
  # Returns true or false.
  def other_year_selected?
    !preset_years.include?(Current.setting.end_year)
  end

  def custom_years
    (Setting::MIN_YEAR..Setting::MAX_YEAR)
  end

  # Public: The CSS class which may be used to represent the area.
  #
  # Returns true or false.
  def area_css_class(area)
    return '' if %w[UKNI01_northern_ireland IEUKNI_island_of_ireland].include?(area.area)
    return area.area.downcase if area.country_area.area == 'eu'

    area ? area.country_area.area : ''
  end

  # Public: Returns an image tag to the flag representing the given area.
  def area_flag_icon(area_or_code)
    unless area_or_code.is_a?(Engine::Area)
      area_or_code = Engine::Area.find_by_country_memoized(area_or_code)
    end

    path = "flags-24/#{area_css_class(area_or_code).to_s.downcase}.png"
    image_tag(path, class: 'area-flag', alt: '') if asset_exists?(path)
  end

  def placeholder_area_flag
    tag.span(class: 'area-flag placeholder-area-flag')
  end

  # Public: Returns the options for the co2 factsheet.
  def co2_factsheet_options
    {
      area: @area.area,
      host: Settings.ete_url,
      max_year: Setting::MAX_YEAR,
      min_year: Setting::MIN_YEAR,
      default_year: Setting::DEFAULT_YEAR,
      scenario_id: @scenario_id,
      time: @time
    }
  end

  # Public: Path to redirect the user when using an unsupported browser, but they choose to continue
  # anyway.
  def allow_unsupported_browser_path
    url = URI(params[:location] || '/')

    if url.query
      "#{url.path}?#{url.query}&allow_unsupported_browser=true"
    else
      "#{url.path}?allow_unsupported_browser=true"
    end
  end
end

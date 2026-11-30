require "capybara/rspec"
require "capybara/selenium/driver"

Capybara.default_max_wait_time = 5

# Workaround for https://github.com/teamcapybara/capybara/issues/2865
# Capybara 3.40.0's ChromeDriver#reset! calls Storage.clearDataForOrigin with
# origin "*", which Chrome 158+ rejects ("* is not a valid URL"). This mirrors
# 3.40.0's reset! but clears all cookies with Network.clearBrowserCookies and
# clears storage for the app server's origin instead of "*".
# Guarded to 3.40.0 so it drops out on upgrade; remove once a Capybara release
# includes the upstream fix (teamcapybara/capybara#2867 or #2868).
if Capybara::VERSION == "3.40.0"
  module ChromeResetWithoutWildcardOrigin
    def reset!
      return unless @browser

      switch_to_window(window_handles.first)
      window_handles.slice(1..).each { |win| close_window(win) }
      return Capybara::Selenium::Driver.instance_method(:reset!).bind_call(self) if chromedriver_version < 73

      timer = Capybara::Helpers.timer(expire_in: 10)
      begin
        clear_storage unless uniform_storage_clear?
        @browser.navigate.to("about:blank")
        wait_for_empty_page(timer)
      rescue *unhandled_alert_errors
        accept_unhandled_reset_alert
        retry
      end

      origin = Capybara.current_session.server&.base_url
      raise "Cannot clear browser storage: Capybara server is not running" unless origin

      execute_cdp("Network.clearBrowserCookies")
      execute_cdp("Storage.clearDataForOrigin", origin: origin, storageTypes: storage_types_to_clear)
    end
  end

  Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetWithoutWildcardOrigin)
end

RSpec.configure do |config|
  config.before(:each, type: :system) do
    driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 900 ]
  end
end

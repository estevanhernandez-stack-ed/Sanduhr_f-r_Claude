#!/usr/bin/env ruby
# Offline checks for the smoke tools: node matching, dotted state lookups, defaults restore, the
# restore plan, the HTML gallery and whole scenario runs against a fixture snapshot. No running
# app and no real defaults. Exits non-zero on any failure.
require_relative 'lib/smoke_core'
require 'stringio'

FIXTURES = File.join(__dir__, 'fixtures')
SNAPSHOT = File.join(FIXTURES, 'snapshot')
$failures = 0
$checks = 0

def check(what, ok)
  $checks += 1
  return if ok
  $failures += 1
  warn "FAIL: #{what}"
end

def eq(what, got, want)
  check("#{what}: expected #{want.inspect}, got #{got.inspect}", got == want)
end

# Stands in for the running app: snapshots copy the fixture, actions change a copy of its state.
class FakeApp
  attr_reader :actions, :state_now

  def initialize(overrides = {})
    @state_now = YAML.safe_load(File.read(File.join(SNAPSHOT, 'state.yaml'))).merge(overrides)
    @actions = []
  end

  def snapshot(dir, screens: true)
    FileUtils.mkdir_p(dir)
    FileUtils.cp(File.join(SNAPSHOT, 'tree.yaml'), dir)
    File.write(File.join(dir, 'state.yaml'), YAML.dump(@state_now))
    File.write(File.join(dir, 'screen-widget.png'), '') if screens
    File.write(File.join(dir, 'done'), '')
    dir
  end

  def state(dir)
    YAML.safe_load(File.read(File.join(snapshot(dir, screens: false), 'state.yaml')))
  end

  # The ready-made looks (DeskReadyLooks), id to name.
  LOOK_NAMES = { 'fold' => 'Fold', 'ice' => 'Ice', 'terminal' => 'Terminal', 'editorial' => 'Editorial',
                 'marquee' => 'Marquee', 'quiet-corner' => 'Quiet corner', 'dashboard' => 'Dashboard' }.freeze

  # The Desk's widget keys in Settings' order (DeskLayout.widgets), for Arrange mode's Hidden strip.
  ARRANGE_KNOWN = %w[message clock claude meters nowPlaying watchers meetings].freeze

  # The known pieces a layout string leaves out, in Settings' order: `desk_arrange.hidden`.
  def arrange_hidden(layout)
    ARRANGE_KNOWN - layout.to_s.split.map { |w| w.split(':').first }
  end

  def action(name, arg = nil)
    @actions << [name, arg].compact.join(' ')
    s = @state_now
    case name
    when 'desk' then s['desk_enabled'] = s['desk_running'] = (arg == 'on')
    when 'notch' then s['notch'] = (arg == 'on')
    when 'notch-pill'
      # Issue #119: on a notched Mac only force draws it; off clears the override too.
      p = (s['notch_pill'] ||= {})
      p['on'] = arg != 'off'
      p['forced'] = arg == 'force'
      p['shown'] = p['on'] && s['notch'] && (p['forced'] || !s['has_notch'])
      p['frame'] = p['shown'] ? [760, 0, 400, 24] : nil
    when 'just-the-desk'
      s['just_the_desk'] = (arg == 'on')
      s['desk_enabled'] = s['desk_running'] = true if arg == 'on'
    when 'camera-light' then s['camera_light'] = (arg == 'on')
    when 'look'
      # 2.49: a ready-made look through the applier; put-back is Put my Desk back (the look before the first one).
      d = (s['desk'] ||= { 'glow' => false, 'glow_strength' => 0.6, 'look' => nil, 'look_line' => nil, 'designs_count' => 0 })
      if arg == 'put-back'
        d.merge!(@look_before) if @look_before
        @look_before = nil
      else
        name = LOOK_NAMES.fetch(arg) { raise Smoke::Failure, "look: unknown look #{arg}" }
        line = d['look'] == arg ? "#{name} is your Desk already." : "#{name} is on your Desk."
        @look_before ||= { 'glow' => d['glow'], 'glow_strength' => d['glow_strength'], 'look' => d['look'] }
        d.merge!('glow' => arg == 'marquee', 'look' => arg)
        d['glow_strength'] = 0.6 if arg == 'marquee'
        unless s['desk_enabled']
          s['desk_enabled'] = s['desk_running'] = true
          line += ' The Desk was switched on.'
        end
        d['look_line'] = line
      end
    when 'glow', 'pulse'
      s['glow_count'] = s['glow_count'].to_i + 1
      s['glow_shape'] = s['desk_running'] && s['notch'] ? 'island' : 'plain'
      s['pulse_count'] = s['pulse_count'].to_i + 1 if name == 'pulse'
    when 'show-widget' then s['widget_visible'] = true
    when 'hide-widget' then s['widget_visible'] = false
    when 'settings'
      # "notch glow" (slice 3): a page and an anchor, scrolled into view.
      page, *anchor = arg.to_s.split(/[ #]/)
      s['settings_open'] = true
      if page
        s['settings_section'] = page
        s['settings_anchor'] = anchor.empty? ? nil : anchor.join('-')
        s['settings_anchor_visible'] = anchor.empty? ? nil : true
      end
      s['settings_preview'] = page if %w[message].include?(page)
      (s['message_editor'] ||= {})['open'] = (s['settings_section'] == 'message')
    when 'settings-search'
      # The sidebar search's best match, as SettingsSearch ranks it.
      page, anchor = { 'glow' => %w[notch glow], 'percent' => %w[general menu-bar-shows],
                       'margins' => %w[deskLayout margins], 'meters above' => %w[mods meters] }.fetch(arg)
      s.merge!('settings_open' => true, 'settings_section' => page, 'settings_anchor' => anchor,
               'settings_anchor_visible' => true)
    when 'message-editor'
      e = (s['message_editor'] ||= {})
      if arg == 'add'
        s['settings_open'] = true
        s['settings_section'] = s['settings_preview'] = 'message'
        s['settings_anchor'] = 'new-line'
        s['settings_anchor_visible'] = true
        e.merge!('open' => true, 'rows' => e['rows'].to_i + 1, 'styled' => e['styled'].to_i + 1, 'unsaved' => true,
                 'added' => 'Fri: {ink:#ff7e5f,#feb47b,#ffd86f} {font:script} {sweep} ship it.')
      elsif arg == 'revert' && e['added']
        e.merge!('rows' => e['rows'].to_i - 1, 'styled' => e['styled'].to_i - 1, 'unsaved' => false, 'added' => nil)
      end
    when 'close-settings' then s['settings_open'] = false
    when 'widget-from-file'
      # Spec 20: the hook reads the zip at an absolute path and installs it as the panel does. Two fixture zips:
      # a good sprite (made here, the companion's pick) and a palette the validator refuses (nothing changes).
      raise Smoke::Failure, 'widget-from-file needs an absolute .zip path' unless arg.to_s.start_with?('/') && arg.end_with?('.zip')
      w = (s['widgets'] ||= { 'installed' => [], 'companion_pick' => nil, 'companion_active' => nil, 'file_install' => nil })
      case File.basename(arg)
      when 'good-sprite.zip'
        w['installed'].reject! { |p| p['id'] == 'good-sprite' }
        w['installed'] << { 'id' => 'good-sprite', 'kind' => 'sprite', 'source' => 'local' }
        w['companion_pick'] = w['companion_active'] = 'good-sprite'
        w['file_install'] = 'Fixture sprite is your companion now. Turn the Desk on in Settings, Desk to see it.'
      when 'bad-no-license.zip'
        w['file_install'] = 'LICENSE is missing; every pack carries its own license text.'
      else
        w['file_install'] = "The file couldn't be read, so nothing was installed."
      end
    when 'widget-remove'
      w = s['widgets']
      ok = w.is_a?(Hash) && w['installed'].any? { |p| p['id'] == arg && p['source'] == 'local' }
      raise Smoke::Failure, "widget-remove: #{arg} is not an installed made-here pack" unless ok
      w['installed'].reject! { |p| p['id'] == arg }
    when 'hot-key'
      which, keys = arg.split(' ', 2)
      anyway = keys.end_with?(' anyway')
      keys = keys.delete_suffix(' anyway')
      defaults = { 'settings' => '⌥S', 'join' => '⌥J' }
      keys = { 'default' => defaults[which], 'ctrl-opt-s' => '⌃⌥S', 'ctrl-opt-j' => '⌃⌥J', 'ctrl-↑' => '⌃↑' }.fetch(keys, keys)
      other = which == 'settings' ? 'join' : 'settings'
      raise Smoke::Failure, 'hot-key refused: already in use' if s['hot_keys']["#{other}_keys"] == keys
      # Item 73: keys macOS uses are refused in state, unless anyway; the default never is.
      clash = { '⌃↑' => 'Mission Control' }[keys]
      if clash && !anyway
        s['hot_keys']["#{which}_refusal"] = 'macos'
      else
        s['hot_keys']["#{which}_keys"] = keys
        s['hot_keys']["#{which}_refusal"] = nil
        s['hot_keys']["#{which}_clash"] = clash
      end
    when 'desk-arrange'
      a = (s['desk_arrange'] ||= {})
      case arg
      when 'start'
        unless a['active']
          a.merge!('active' => true, 'changed' => false, 'working' => s['layout'], 'click_through' => 'whole',
                   'bar_visible' => true, 'hidden' => arrange_hidden(s['layout']))
          # Settings steps aside while arranging and comes back after.
          @arrange_hid_settings = s['settings_open'] == true
          s['settings_open'] = false
        end
      when 'test'
        a.merge!('changed' => true, 'working' => s['layout'].sub('clock:bl', 'clock:tr:1.2')) if a['active']
      when 'hide'
        # The first placed piece's word goes, as its Hide button takes it.
        if a['active'] && !a['working'].to_s.empty?
          a['working'] = a['working'].split.drop(1).join(' ')
          a.merge!('changed' => true, 'hidden' => arrange_hidden(a['working']))
        end
      when 'show'
        # The Hidden strip's first piece comes back at its default anchor at size 1, seated by
        # Settings' order, as its Show button puts it.
        if a['active'] && !a['hidden'].to_a.empty?
          piece = a['hidden'].first
          words = a['working'].to_s.split
          at = words.index { |w| ARRANGE_KNOWN.index(w.split(':').first).to_i > ARRANGE_KNOWN.index(piece) } || words.length
          words.insert(at, "#{piece}:#{piece == 'message' ? 'tl' : 'bl'}")
          a.merge!('working' => words.join(' '), 'changed' => true, 'hidden' => arrange_hidden(words.join(' ')))
        end
      when 'done', 'cancel'
        if a['active'] && a['changed'] && arg == 'done'
          s['layout'] = a['working']
          s['desk_pieces'].each { |p| p.merge!('anchor' => 'tr', 'order' => 0, 'scale' => 1.2) if p['piece'] == 'clock' }
        end
        if a['active'] && @arrange_hid_settings
          s['settings_open'] = true
          @arrange_hid_settings = false
        end
        a.merge!('active' => false, 'changed' => false, 'working' => nil, 'click_through' => 'drawn',
                 'bar_visible' => false, 'hidden' => [])
      end
    when 'demo'
      # Item 72, slice 4: sample meters on the widget and the Desk, two sample accounts; off puts
      # the real state back.
      if arg == 'on'
        unless s['demo'] && s['demo']['active']
          @before_demo = { 'meters' => s['meters'], 'demo' => s['demo'] }
          @before_lock_line = s['lock_line']
          s['meters'] = [{ 'tier' => 'five_hour', 'label' => 'Session (5hr)', 'percent' => 42, 'fill' => 0.42,
                           'pace' => 0.6, 'reset' => 'Today 5:00 PM', 'warning' => false }] if Array(s['meters']).empty?
        end
        # usage_rows counts the Usage page's charts as drawn: 0 until the page opens.
        s['lock_line'] = { 'on' => false, 'helper' => 'off', 'text' => 'Claude 42% · resets 5:00 PM', 'length' => 27 }
        s['demo'] = { 'active' => true, 'widget_tiers' => 3, 'desk_line' => true, 'notch_meters' => true,
                      'accounts' => 2, 'usage_rows' => 0 }
      elsif @before_demo
        s.merge!(@before_demo)
        s['lock_line'] = @before_lock_line
        @before_demo = nil
      end
    when 'usage'
      s['demo']['usage_rows'] = 3 if s['demo'].is_a?(Hash) && s['demo']['active']
      s['settings_open'] = true
      s['settings_section'] = 'usage'
      s['usage_page'] = { 'open' => true, 'tab' => arg || 'overview' }
    when 'whats-new' then (s['whats_new'] ||= {})['open'] = true
    when 'close-whats-new' then (s['whats_new'] ||= {})['open'] = false
    when 'tour', 'tour-step'
      t = (s['tour'] ||= {})
      t['open'] = true
      t['step'] = [[(arg || 1).to_i, 1].max, t['steps_shown'].to_i].min
    when 'close-tour' then (s['tour'] ||= {}).merge!('open' => false, 'step' => 0)
    when 'theme' then s['theme'] = arg
    when 'account' then s['account_ref'] = s['account_ref'] == '104ab921' ? '0f1e2d3c' : '104ab921'
    when 'tool'
      if arg == 'pacing' then s['pacing_pinned'] = !s['pacing_pinned']
      else s['active_tool'] = s['active_tool'] == arg ? nil : arg
      end
    when 'av-test'
      which, on = arg.to_s.split
      a = (s['av_indicators'] ||= { 'camera' => false, 'mic' => false, 'shown' => 'none' })
      a[which] = (on == 'on') if %w[camera mic].include?(which)
    when 'reset'
      # Slice 5: the dry run only, the plan as kinds and counts; the app refuses any other arg.
      raise Smoke::Failure, 'reset needs arg=--dry-run' unless %w[--dry-run dry-run].include?(arg)
      s['reset_dry_run'] = {
        'touched' => false, 'folders' => 1,
        'steps' => [{ 'part' => 'claude_code', 'kind' => 'claude_code_entry', 'count' => 2 },
                    { 'part' => 'accounts', 'kind' => 'account', 'count' => 2 },
                    { 'part' => 'records', 'kind' => 'support_files', 'count' => 9 },
                    { 'part' => 'desk_messages', 'kind' => 'desk_messages', 'count' => 1 },
                    { 'part' => 'settings', 'kind' => 'preferences', 'count' => 2 }]
      }
    when 'setup'
      # Set up Sanduhr: desktop and usage ticks only; drawers are left as they are.
      st = (s['setup'] ||= {})
      arg.to_s.split.each do |w|
        k, v = w.split('=')
        st[k] = (v == 'on') if %w[desktop usage].include?(k)
      end
      st['pending'] = false
      s['desk_enabled'] = s['desk_running'] = st['desktop'] || st['drawers']
    when 'drawers'
      # Item 7: a fixture Desktop of 5 loose files sorts into 2 drawers (3 and 2 files); off puts it back.
      d = (s['drawers'] ||= {})
      case arg
      when 'on' then d['on'] = true
      when 'sort' then d['review_pending'] = true if d['on']
      when 'apply'
        if d['review_pending']
          d.merge!('review_pending' => false, 'drawers' => 2, 'files' => [3, 2])
        end
      when 'off' then d.merge!('on' => false, 'review_pending' => false, 'drawers' => 0, 'files' => [])
      end
    when 'launcher-test'
      # Launcher part 1: made-up buttons, counts only. Frames are the Desk's, so a button adds a launcher_button frame.
      l = (s['launcher'] ||= { 'buttons' => 0, 'roaming' => 0, 'guard' => false })
      case arg
      when 'add-app', 'add-link' then l['buttons'] += 1 if l['buttons'] < 8
      when 'clear' then l['buttons'] = 0
      end
      s['desk_frames'] = Array(s['desk_frames']).reject { |f| f['kind'] == 'launcher_button' } +
                         (0...l['buttons']).map { |i| { 'kind' => 'launcher_button', 'key' => i.to_s, 'clickable' => true, 'frame' => [400 + i * 100, 700, 96, 96] } }
    when 'watch-test'
      w = (s['watchers'] ||= { 'count' => 0, 'states' => [], 'placements' => [] })
      case arg
      when 'start' then w.merge!('count' => 1, 'states' => ['running'])
      when 'wait'
        if w['count'] == 1
          w['states'] = ['waiting']
          l = s['lock_line']
          l['text'] = "#{l['text']} · 1 waiting for you"
          l['length'] = l['text'].length
        end
      when 'pass' then w['states'] = ['passed'] if w['count'] == 1
      when 'fail' then w['states'] = ['failed'] if w['count'] == 1
      when 'clear'
        w.merge!('count' => 0, 'states' => [])
        l = s['lock_line']
        l['text'] = l['text'].sub(' · 1 waiting for you', '')
        l['length'] = l['text'].length
      end
    end
  end
end

include Smoke

# --- The fixture parses as the app writes it -------------------------------------------------

tree = YAML.safe_load(File.read(File.join(SNAPSHOT, 'tree.yaml')))
state = YAML.safe_load(File.read(File.join(SNAPSHOT, 'state.yaml')))
eq('windows in the fixture', tree.map { |w| w['window'] }, %w[widget settings sheet sheet-2])
eq('quoted percent stays a string', tree[0]['tree'][0]['children'][1]['value'], '7%')
eq('quoted version stays a string', state['version'], '2.1.0')
eq('credentials store is a name, never a value', state['credentials_store'], 'file')
# Item 36: the account is a hash, never a label; following is two switches.
check('account_ref is 8 hex digits', state['account_ref'].to_s =~ /\A[0-9a-f]{8}\z/)
eq('accounts count', state['accounts_count'], 2)
eq('plan is a name, never a riff or tier', state['plan'], 'Max ×20')
eq('follow off by default', [state['follow'], state['follow_paused']], [false, false])
# Item 43: the active account's Meter history, 30 days unless switched off (0); never a label.
eq('meter history kept 30 days by default', state['history_days'], 30)
# Item 44: the active account's data choices, defaults until chosen; never a label or a path.
eq('data choices default to nothing tracked or shared', state['data'],
   { 'activity' => 'off', 'names' => 'names', 'share' => 'off', 'folder_linked' => false })
check('data block holds no path', !state['data'].to_s.include?('/'))
# Item 45: live Claude Code activity, counts only: not read while activity is off.
eq('local activity not read by default', state['local_activity'], { 'reading' => false, 'events' => 0 })
# Item 46: the vault, flags and a count only: nothing recorded by default.
eq('nothing recorded by default', state['vault'], { 'recording' => false, 'months' => 0, 'last_ingest_ok' => false })
# Item 49: Claude Code folders holding Sanduhr's entries, counts only: none by default.
eq('no integration installed by default', state['integrations'], { 'mcp_installed' => 0, 'statusline_installed' => 0, 'meters_installed' => 0, 'hooks_installed' => 0 })
check('integrations block holds no path', !state['integrations'].to_s.include?('/'))
# Item 48: the Claude Usage page, open and its tab only: never a label, a project or a number.
eq('usage page closed on its first tab', state['usage_page'], { 'open' => false, 'tab' => 'overview' })
# Item 37: Claude Usage, Meters: its choices and counts, never a label or a reading.
eq('meter history keys', state['meter_history'].keys, %w[all window rows series])
check('meter history holds only flags, a window and counts',
      state['meter_history'].values.all? { |v| v == true || v == false || v.is_a?(Integer) || %w[week month].include?(v) })
# Item 38: the menu bar choice, Whichever is higher until changed.
eq('menu bar follows the higher limit by default', state['menu_bar'], 'higher')
eq('the hourglass shows by default', state['menu_bar_item'], 'shown')
eq('no limit hidden by default', state['hidden_limits'], [])
# Item 42: only limits believed temporary can be hidden; raw values only, never labels.
eq('no temporary limit in the fixture', state['temporary_limits'], [])
# Item 39: silencing a limit from its menu shows here; the session warns only once switched on.
eq('only the session silenced by default', state['silenced_limits'], ['five_hour'])
# Item 41: the Desk's click areas, checked in the app; kinds and keys only, never labels or titles.
# Item 59: each drawn piece's anchor, place in its stack and size, in the layout's order.
eq('desk pieces follow the layout', state['desk_pieces'].map { |p| [p['piece'], p['anchor'], p['order']] },
   [['message', 'tl', 0], ['clock', 'bl', 0], ['meters', 'bl', 1], ['meetings', 'bl', 2]])
eq('desk pieces at size 1 in the fixture', state['desk_pieces'].map { |p| p['scale'] }.uniq, [1])
eq('select a piece by name', State.dig(state, 'desk_pieces[piece=meters].order'), [true, 1])
eq('no companion in the fixture', state['companion'], nil)
eq('desk frames ok in the fixture', [state['desk_frames_ok'], state['desk_frames_problem']], [true, nil])
eq('desk frame kinds', state['desk_frames'].map { |f| f['kind'] }, %w[meters meter_row meter_row meetings clock message])
# "Clock and message take clicks": on in the fixture; desk-layout.yaml's check that, off, neither
# the clock nor the message is a click area.
eq('piece clicks on in the fixture', state['desk_piece_clicks'], true)
# "Plate behind the text": off in the fixture, what an absent key reads as; a new install writes it on.
eq('plate off in the fixture', state['desk_plate'], false)
# "Keep the Desk under desktop icons": off in the fixture, what an absent key reads as.
eq('under icons off in the fixture', state['desk_under_icons'], false)
# "OLED care": off in the fixture, what an absent key reads as.
eq('oled care off in the fixture', state['oled_care'], false)
# 2.49: the glow off at its default strength and no ready-made look in the fixture.
eq('desk look in the fixture', state['desk'], { 'glow' => false, 'glow_strength' => 0.6, 'look' => nil, 'look_line' => nil,
                                                'designs_count' => 0 })
eq('no saved designs in the fixture', State.dig(state, 'desk.designs_count'), [true, 0])
eq('dotted desk.look lookup', State.dig(state, 'desk.look'), [true, nil])
look_app = FakeApp.new('desk_enabled' => false, 'desk_running' => false)
look_app.action('look', 'marquee')
eq('a look applied', look_app.state_now['desk'], { 'glow' => true, 'glow_strength' => 0.6, 'look' => 'marquee',
                                                  'look_line' => 'Marquee is on your Desk. The Desk was switched on.', 'designs_count' => 0 })
look_app.action('look', 'marquee')
eq('the same look again', look_app.state_now['desk']['look_line'], 'Marquee is your Desk already.')
look_app.action('look', 'put-back')
eq('put my desk back', look_app.state_now['desk'].values_at('glow', 'look'), [false, nil])
check('an unknown look is refused', begin; look_app.action('look', 'disco'); false; rescue Smoke::Failure; true; end)
# Issue #119: the top-center pill is off, not forced and not up in the fixture; its frame is null
# until it is. The `on` key is quoted in the fixture, so it reads as a key and not as true.
eq('pill off in the fixture', state['notch_pill'], { 'on' => false, 'forced' => false, 'shown' => false, 'frame' => nil })
# Drawers: off in the fixture, counts and flags only (the `on` key is quoted); permission is unknown until the Desktop is read.
eq('drawers in the fixture', state['drawers'],
   { 'on' => false, 'drawers' => 0, 'files' => [], 'permission' => 'unknown', 'review_pending' => false, 'journal_open' => false })
# Set up Sanduhr: five booleans, nothing else. The fixture is an upgrade that kept its meters.
eq('setup in the fixture', state['setup'],
   { 'desktop' => true, 'drawers' => false, 'usage' => true, 'migrated' => true, 'pending' => false })
# Agent sources (2.46.0): the Sources group, the Codex service, the widget layout, the menu bar's text, the footer and the Vault's
# agent roots. A Claude-only Mac: Codex and Antigravity off, no combined bar, one headerless section, no agent pieces in the footer.
eq('sources: Claude only, Primary resolved to Claude', [state['sources']['primary'], state['sources'].slice('claude', 'codex', 'antigravity').map { |_, v| v['on'] }], ['claude', [true, false, false]])
eq('sources: colors are #RRGGBB', state['sources'].reject { |k, _| k == 'primary' }.map { |_, v| v['color'] }, %w[#E0875A #2FB5A3 #7B8CF0])
eq('sources: consent for the agents, none for Claude Code', state['sources'].reject { |k, _| k == 'primary' }.map { |_, v| v['mcp'] }, [nil, false, false])
eq('codex block keys', state['codex'].keys, %w[running as_of fresh_tiers empty_state tiers])
eq('codex tiers are the two windows', state['codex']['tiers'].keys, %w[five_hour seven_day])
eq('widget sources: no combined bar, one Claude section', [state['widget_sources']['combined'], State.dig(state, 'widget_sources.sections[source=claude].content')], [[], [true, 'cards']])
eq('widget sources: a section is selectable by source', State.dig(state, 'widget_sources.sections[source=claude].collapsed'), [true, false])
eq('menu bar display keys', state['menu_bar_display'].keys, %w[text tooltip])
check('footer is the updated line', state['footer'].start_with?('Updated '))
eq('no agent roots in the Vault by default', state['vault_agents'], [])
check('the sources blocks hold no path', %w[sources codex widget_sources menu_bar_display footer vault_agents].none? { |k| state[k].to_s.include?('/') })
# Agent notifications (2.47.0): the settings the rules read and the last decision, the agent turn cards and what the watcher
# follows. A Claude-only Mac that has not seen an event: the defaults, no last decision, no cards, nothing followed.
eq('agent notifications: the settings keys', state['agent_notifications'].keys,
   %w[banner card glow_finished glow_waiting skip_in_front idle threshold quiet_hours events last])
eq('agent notifications: the defaults before any event',
   state['agent_notifications'].reject { |k, _| k == 'last' },
   { 'banner' => true, 'card' => true, 'glow_finished' => false, 'glow_waiting' => false, 'skip_in_front' => true,
     'idle' => false, 'threshold' => 60, 'quiet_hours' => false, 'events' => 0 })
eq('agent notifications: no last decision before an event', state['agent_notifications']['last'], nil)
eq('no turn cards and nothing followed in the fixture', [state['turn_cards'], state['agent_watch']], [[], []])
check('the agent notification blocks hold no path', %w[agent_notifications turn_cards agent_watch].none? { |k| state[k].to_s.include?('/') })
# #137: the lock screen line is off in the fixture, its switch key quoted like the pill's.
eq('lock line in the fixture', state['lock_line'].keys, %w[on helper text length])
eq('lock line is off and as long as its text', [state['lock_line']['on'], state['lock_line']['length']],
   [false, state['lock_line']['text'].length])
no_pieces = { 'desk_frames' => '/\A(?!.*(clock|message))/m' }
check('the clock and message are click areas in the fixture', State.check(state, no_pieces).length == 1)
check('off, neither is a click area',
      State.check(state.merge('desk_frames' => state['desk_frames'].reject { |f| %w[clock message].include?(f['kind']) }), no_pieces).empty?)
check('desk frames are [x, y, w, h] in whole points',
      state['desk_frames'].all? { |f| f['frame'].length == 4 && f['frame'].all? { |n| n.is_a?(Integer) } })
check('desk frames carry no labels or titles',
      state['desk_frames'].all? { |f| (f.keys - %w[kind key clickable frame]).empty? })
# Item 56: the Dock as the Desk sees it; its side, auto-hide and the inset applied now.
# Item 57: What's New, a version, a count and two flags; nothing pending once seen.
eq('whats new seen in the fixture', state['whats_new'],
   { 'last_seen' => '2.1.0', 'pending' => 0, 'open' => false, 'hide_after_updates' => false })
# Item 61: the welcome tour, flags and counts; done in the fixture, so it is not pending.
eq('tour done and closed in the fixture', state['tour'],
   { 'open' => false, 'step' => 0, 'steps_shown' => 5, 'done' => true, 'pending' => false })
app_tour = FakeApp.new
app_tour.action('tour-step', '9')
eq('tour-step stays within the steps shown', app_tour.state_now['tour']['step'], 5)
app_tour.action('close-tour')
eq('close-tour closes', [app_tour.state_now['tour']['open'], app_tour.state_now['tour']['step']], [false, 0])
eq('dock at the bottom, shown, nothing applied in the fixture', state['dock'],
   { 'side' => 'bottom', 'autohide' => false, 'inset' => 0 })
app_acct = FakeApp.new
app_acct.action('account', 'next')
check('account next changes account_ref', app_acct.state_now['account_ref'] != state['account_ref'])

# --- Match -------------------------------------------------------------------------------------

eq('regex parse', Match.regex('/camera/i'), /camera/i)
eq('plain string is not a regex', Match.regex('camera'), nil)
check('number matches numeric string', Match.value?('1', 1))
check('true matches a switch reading 1', Match.value?(true, 1))
check('false matches a switch reading 0', Match.value?(false, 0))
check('false does not match 1', !Match.value?(false, 1))
check('nil matches only nil', Match.value?(nil, nil) && !Match.value?(nil, 0))
check('regex needs a value', !Match.value?('/x/', nil))

node, why = Match.in_window(tree, 'settings', { 'role' => 'AXCheckBox', 'label' => 'Extend the camera notch' })
check('finds the notch switch', node && node['value'] == 0 && why.nil?)
node, = Match.in_window(tree, 'settings', { 'label' => '/^text beside the camera/i', 'enabled' => false })
check('regex label and enabled false', !node.nil?)
node, = Match.in_window(tree, 'settings', { 'label' => 'Notch', 'value' => 1 })
check('finds a nested row', !node.nil?)
node, = Match.in_window(tree, 'settings', { 'label' => 'Extend the camera notch', 'value' => 1 })
check('every field must match', node.nil?)
node, = Match.in_window(tree, 'widget', { 'value' => '/%$/' })
eq('regex on values', node && node['value'], '7%')
node, why = Match.in_window(tree, 'notch', { 'label' => 'x' })
check('missing window says so', node.nil? && why == 'no notch window on screen')
node, = Match.in_window(tree, 'widget', { 'text' => '/^Session/' })
check('text matches a value', !node.nil?)
node, = Match.in_window(tree, 'settings', { 'text' => 'Sidebar' })
check('text matches a label', !node.nil?)
node, = Match.in_window(tree, 'sheet', { 'label' => 'Later' })
check('sheet matches its numbered duplicates', !node.nil?)
eq('window names with duplicates', Match.windows(tree, 'sheet').map { |w| w['window'] }, %w[sheet sheet-2])

# --- State -------------------------------------------------------------------------------------

eq('dotted list index', State.dig(state, 'meters.0.label'), [true, 'Session (5hr)'])
eq('dotted map', State.dig(state, 'alerts.delivery'), [true, 'banner'])
eq('present null', State.dig(state, 'meters.1.pace'), [true, nil])
eq('negative index', State.dig(state, 'meters.-1.tier'), [true, 'seven_day'])
eq('past the end', State.dig(state, 'meters.5.label'), [false, nil])
eq('missing key', State.dig(state, 'nope.x'), [false, nil])
eq('index into a map', State.dig(state, 'alerts.0'), [false, nil])
eq('select a list item by a field', State.dig(state, 'desk_frames[kind=meter_row].key'), [true, 'five_hour'])
eq('select then index', State.dig(state, 'desk_frames[kind=meters].frame.2'), [true, 358])
# When nothing is playing: the choice by name, and each notch place's effective content.
eq('now playing idle defaults to automatic', state['now_playing_idle'], 'automatic')
eq('notch shows each place', state['notch_shows'], { 'left' => 'meetingOrTime', 'right' => 'meters', 'strip' => 'meetingOrMeters' })
eq('state check reads notch shows', State.check(state, { 'notch_shows.right' => 'meters', 'now_playing_idle' => 'automatic' }), [])
eq('select a field compared as text', State.dig(state, 'desk_frames[clickable=false].kind'), [true, 'meetings'])
eq('select with no match', State.dig(state, 'desk_frames[kind=note].frame'), [false, nil])
eq('select on a map', State.dig(state, 'alerts[kind=x]'), [false, nil])
eq('select a missing list', State.dig(state, 'nope[kind=x]'), [false, nil])
eq('meters need met', Needs.unmet('meters', state), nil)
check('meters need unmet without the meters', Needs.unmet('meters', state.merge('desk_frames' => [])).to_s.include?('no meters'))
eq('state check passes', State.check(state, { 'settings_section' => 'notch', 'meters.0.percent' => 7, 'desk_running' => true }), [])
eq('state check failures', State.check(state, { 'meters.0.percent' => 8, 'gone' => 1 }),
   ['meters.0.percent: expected 8, got 7', 'gone: not in state'])

# --- Defaults restore --------------------------------------------------------------------------

mem = MemoryDefaults.new({ [DOMAIN, 'alertSound'] => %w[string Glass], [DESK_DOMAIN, 'layout'] => %w[array x] })
d = Defaults.new(mem)
d.write(nil, 'alertSound', 'string', 'Ping')
d.write('desk', 'notchWings', 'float', '50')
d.write(nil, 'alertSound', 'string', 'Basso')
eq('writes land', mem.read(DOMAIN, 'alertSound'), %w[string Basso])
eq('desk alias and cast', mem.read(DESK_DOMAIN, 'notchWings'), ['float', 50.0])
begin
  d.write('desk', 'layout', 'string', 'y')
  check('refuses to touch a type it cannot restore', false)
rescue Failure
  check('refuses to touch a type it cannot restore', mem.read(DESK_DOMAIN, 'layout') == %w[array x])
end
begin
  d.write(nil, 'k', 'date', 'x')
  check('refuses unknown write types', false)
rescue Failure
  check('refuses unknown write types', true)
end
done = d.restore!
eq('restore puts the first value back', mem.read(DOMAIN, 'alertSound'), %w[string Glass])
eq('restore deletes what was not there', mem.read(DESK_DOMAIN, 'notchWings'), nil)
eq('restore report', done, ["#{DESK_DOMAIN} notchWings deleted", "#{DOMAIN} alertSound = \"Glass\""])
eq('restore twice is a no-op', d.restore!, [])
eq('bool cast', Defaults.cast('bool', 'true'), true)
eq('defaults read-type parse', ShellDefaults.parse_type("Type is boolean\n"), 'boolean')

# --- Restore plan ------------------------------------------------------------------------------

base = { 'desk_enabled' => true, 'notch' => false, 'widget_visible' => false, 'settings_open' => false,
         'settings_section' => 'general', 'active_tool' => nil, 'pacing_pinned' => false }
eq('nothing changed', Restore.plan(base, base), [])
eq('desk and notch back', Restore.plan(base, base.merge('desk_enabled' => false, 'notch' => true)),
   [%w[desk on], ['hide-widget', nil], %w[notch off]])
eq('desk back first, then the widget as it was',
   Restore.plan(base.merge('widget_visible' => true), base.merge('desk_enabled' => false, 'widget_visible' => true)),
   [%w[desk on], ['show-widget', nil]])
eq('a tool closes on a widget shown after the desk switch',
   Restore.plan(base.merge('widget_visible' => true),
                base.merge('desk_enabled' => false, 'widget_visible' => true, 'active_tool' => 'snake')),
   [%w[desk on], ['show-widget', nil], %w[tool snake], ['show-widget', nil]])
eq('close What\'s New opened by the scenario',
   Restore.plan(base, base.merge('whats_new' => { 'open' => true })), [['close-whats-new', nil]])
eq('What\'s New left open stays open', Restore.plan(base.merge('whats_new' => { 'open' => true }),
                                                    base.merge('whats_new' => { 'open' => true })), [])
eq('close the tour opened by the scenario',
   Restore.plan(base, base.merge('tour' => { 'open' => true })), [['close-tour', nil]])
eq('the tour left open stays open', Restore.plan(base.merge('tour' => { 'open' => true }),
                                                 base.merge('tour' => { 'open' => true })), [])
eq('close settings opened by the scenario', Restore.plan(base, base.merge('settings_open' => true)), [['close-settings', nil]])
eq('reopen settings at its section',
   Restore.plan(base.merge('settings_open' => true, 'settings_section' => 'alerts'),
                base.merge('settings_open' => true, 'settings_section' => 'notch')), [%w[settings alerts]])
eq('tool off, then hide the widget again',
   Restore.plan(base, base.merge('active_tool' => 'snake', 'widget_visible' => true)),
   [%w[tool snake], ['hide-widget', nil]])
eq('pacing on a hidden widget shows it first',
   Restore.plan(base, base.merge('pacing_pinned' => true)),
   [['show-widget', nil], %w[tool pacing], ['hide-widget', nil]])
eq('camera light switched on by hand goes off',
   Restore.plan(base, base.merge('camera_light' => true)), [%w[camera-light off]])
eq('theme picked by the scenario goes back',
   Restore.plan(base.merge('theme' => 'obsidian'), base.merge('theme' => 'match-desk')), [%w[theme obsidian]])
eq('theme unchanged or unknown before is left alone',
   [Restore.plan(base.merge('theme' => 'aurora'), base.merge('theme' => 'aurora')),
    Restore.plan(base, base.merge('theme' => 'match-desk'))], [[], []])
eq('watchers a scenario put up are cleared',
   Restore.plan(base, base.merge('watchers' => { 'count' => 1 })), [%w[watch-test clear]])
eq('launcher buttons a scenario added are cleared',
   Restore.plan(base, base.merge('launcher' => { 'buttons' => 2 })), [%w[launcher-test clear]])
eq('launcher buttons there before are left alone',
   [Restore.plan(base.merge('launcher' => { 'buttons' => 1 }), base.merge('launcher' => { 'buttons' => 3 })),
    Restore.plan(base, base)], [[], []])
eq('watchers there before are left alone',
   [Restore.plan(base.merge('watchers' => { 'count' => 2 }), base.merge('watchers' => { 'count' => 3 })),
    Restore.plan(base.merge('watchers' => { 'count' => 0 }), base.merge('watchers' => { 'count' => 0 }))], [[], []])
eq('faked camera and mic go back to the real signals',
   Restore.plan(base, base.merge('av_indicators' => { 'camera' => true, 'mic' => true, 'shown' => 'badge' })),
   [['av-test', 'camera off'], ['av-test', 'mic off']])
eq('a camera in use before is left alone',
   Restore.plan(base.merge('av_indicators' => { 'camera' => true }), base.merge('av_indicators' => { 'camera' => true })), [])
eq('av indicators state is two booleans and a place', state['av_indicators'],
   { 'camera' => false, 'mic' => false, 'shown' => 'none' })
# Item 64: the Mods page, flags and counts only: never a mod's name, a path or a report.
eq('mods page keys', state['mods_page'].keys,
   %w[open loaded folders mods plugins enabled missing checked cli])
check('mods page holds only flags and counts',
      state['mods_page'].values.all? { |v| v == true || v == false || v.is_a?(Integer) })
# Item 71, slice 1: Mods & Config's tab and Catalog counts only: never a name, label, path or value.
eq('mods config keys', state['mods_config'].keys,
   %w[tab seats cards available needs_look duplicates work_only shown selected by_seat])
check('mods config holds a tab word and counts only',
      %w[catalog seat].include?(state['mods_config']['tab']) &&
      state['mods_config'].reject { |k, _| %w[tab by_seat].include?(k) }.values.all? { |v| v.is_a?(Integer) } &&
      state['mods_config']['by_seat'].is_a?(Array))
# Item 69: Settings, Message's editor, counts and flags; `added` only ever the smoke's own line.
eq('message editor keys', state['message_editor'].keys, %w[open mode rows styled raw notes unsaved today_special added])
eq('message editor in the fixture: the starter file, nothing unsaved',
   state['message_editor'].values_at('rows', 'styled', 'raw', 'notes', 'unsaved', 'added'), [3, 3, 0, 4, false, nil])
eq('lines a scenario added are reverted',
   Restore.plan(base, base.merge('message_editor' => { 'unsaved' => true })), [%w[message-editor revert]])
eq('edits unsaved before are left alone',
   Restore.plan(base.merge('message_editor' => { 'unsaved' => true }), base.merge('message_editor' => { 'unsaved' => true })), [])
app_me = FakeApp.new('settings_open' => false, 'settings_section' => 'general')
r = Runner.new(app_me, MemoryDefaults.new, File.join(Smoke::OUT, '.selftest-me'), io: StringIO.new, settle: 0, poll: 0.01, within: 0.05)
    .run_file(File.join(Smoke::SCENARIOS, 'message-editor.yaml'))
eq('message editor scenario passes', [r['status'], r['reason']], ['pass', nil])
eq('message editor scenario adds, reverts, then closes Settings', app_me.actions,
   ['settings message', 'message-editor add', 'message-editor revert', 'close-settings'])
FileUtils.rm_rf(File.join(Smoke::OUT, '.selftest-me'))
# 2026-10-08: General's shortcut keys, shown as text; a run puts changed keys back.
eq('hot keys in the fixture', state['hot_keys'].values_at('join_keys', 'settings_keys', 'join_taken', 'settings_taken'),
   ['⌥J', '⌥S', false, false])
# Item 73 b: the app menu check is off by default and nothing has asked for Accessibility.
eq('app menu check in the fixture', state['hot_keys'].values_at('check_app_menus', 'app_menus_trusted'), [false, false])
# Issue #119: a pill a scenario switched on or forced goes back to how it was.
pill_off = { 'on' => false, 'forced' => false, 'shown' => false, 'frame' => nil }
pill_forced = { 'on' => true, 'forced' => true, 'shown' => true, 'frame' => [760, 0, 400, 24] }
eq('a forced pill is put back off',
   Restore.plan(base.merge('notch_pill' => pill_off), base.merge('notch_pill' => pill_forced)), [['notch-pill', 'off']])
eq('a pill switched off goes back to forced',
   Restore.plan(base.merge('notch_pill' => pill_forced), base.merge('notch_pill' => pill_off)), [['notch-pill', 'force']])
eq('a pill switched on goes back on without the override',
   Restore.plan(base.merge('notch_pill' => pill_off.merge('on' => true)), base.merge('notch_pill' => pill_forced)), [['notch-pill', 'on']])
eq('a pill left as it was needs nothing',
   Restore.plan(base.merge('notch_pill' => pill_forced), base.merge('notch_pill' => pill_forced.merge('shown' => false))), [])
eq('restore ends a Just the Desk the run turned on',
   Restore.plan(base.merge('just_the_desk' => false), base.merge('just_the_desk' => true)), [['just-the-desk', 'off']])
eq('restore leaves a Just the Desk that was already on',
   Restore.plan(base.merge('just_the_desk' => true), base.merge('just_the_desk' => true)), [])
# The shipped pill scenario on the fixture (a notched Mac, notch off): the island goes on, the
# override shows the pill, off clears it, and the restore puts the notch back. The fixture tree has
# no pill window, so the tree step is dropped here and runs live.
pill_doc = YAML.safe_load(File.read(File.join(Smoke::SCENARIOS, 'notch-pill.yaml')))
pill_doc['steps'].reject! { |s| s.key?('expect') }
FileUtils.mkdir_p(File.join(Smoke::OUT, '.selftest-pill'))
pill_file = File.join(Smoke::OUT, '.selftest-pill', 'notch-pill.yaml')
File.write(pill_file, YAML.dump(pill_doc))
app_pill = FakeApp.new
r = Runner.new(app_pill, MemoryDefaults.new, File.join(Smoke::OUT, '.selftest-pill', 'out'), io: StringIO.new, settle: 0, poll: 0.01, within: 0.05)
    .run_file(pill_file)
eq('pill scenario passes on the fixture', [r['status'], r['reason']], ['pass', nil])
eq('pill scenario forces the pill, clears it, then puts the notch back', app_pill.actions,
   ['notch on', 'notch-pill force', 'notch-pill off', 'notch off'])
eq('pill scenario leaves the pill off', app_pill.state_now['notch_pill'], pill_off)
# Without the island switch the pill has nothing to draw: the forced override alone shows nothing.
app_dark = FakeApp.new
app_dark.action('notch-pill', 'force')
eq('a forced pill with the island off is not shown', app_dark.state_now['notch_pill'].values_at('on', 'forced', 'shown'), [true, true, false])
FileUtils.rm_rf(File.join(Smoke::OUT, '.selftest-pill'))
# The shipped lock line scenario on the fixture: demo gives the sample line, a waiting watcher adds
# its slot, demo is put back off, and the restore reopens the page Settings was on before.
app_ll = FakeApp.new
r = Runner.new(app_ll, MemoryDefaults.new, File.join(Smoke::OUT, '.selftest-lockline'), io: StringIO.new, settle: 0, poll: 0.01, within: 0.05)
    .run_file(File.join(Smoke::SCENARIOS, 'lock-line.yaml'))
eq('lock line scenario passes on the fixture', [r['status'], r['reason']], ['pass', nil])
eq('lock line scenario drives demo, Settings and the fake watcher', app_ll.actions,
   ['demo on', 'settings lockScreen', 'watch-test start', 'watch-test wait', 'watch-test clear', 'close-settings', 'demo off', 'settings notch'])
FileUtils.rm_rf(File.join(Smoke::OUT, '.selftest-lockline'))
eq('changed shortcut keys are put back',
   Restore.plan(base.merge('hot_keys' => { 'settings_keys' => '⌥S' }), base.merge('hot_keys' => { 'settings_keys' => '⌃⌥S' })), [['hot-key', 'settings ⌥S']])
# The fixture tree holds no Settings page: the state steps run, the tree ones are dropped.
hk_doc = YAML.safe_load(File.read(File.join(Smoke::SCENARIOS, 'shortcut-keys.yaml')))
hk_doc['steps'].reject! { |s| s.key?('expect') }
FileUtils.mkdir_p(File.join(Smoke::OUT, '.selftest-hk'))
hk_file = File.join(Smoke::OUT, '.selftest-hk', 'shortcut-keys.yaml')
File.write(hk_file, YAML.dump(hk_doc))
app_hk = FakeApp.new('settings_open' => false, 'settings_section' => 'general')
r = Runner.new(app_hk, MemoryDefaults.new, File.join(Smoke::OUT, '.selftest-hk', 'out'), io: StringIO.new, settle: 0, poll: 0.01, within: 0.05)
    .run_file(hk_file)
eq('shortcut keys scenario passes', [r['status'], r['reason']], ['pass', nil])
eq('shortcut keys scenario sets, resets, then closes Settings', app_hk.actions,
   ['settings general shortcuts', 'hot-key settings ctrl-opt-s', 'hot-key settings default',
    'hot-key settings ctrl-↑', 'hot-key settings ctrl-↑ anyway', 'hot-key settings default',
    'settings general surfaces', 'close-settings'])
FileUtils.rm_rf(File.join(Smoke::OUT, '.selftest-hk'))
# Item 72, slice 3: anchors, the search and settings_anchor_visible.
eq('settings anchor keys in the fixture', state.values_at('settings_anchor', 'settings_anchor_visible', 'settings_preview_folded'),
   [nil, nil, nil])
# The fixture tree holds no Settings page, so the run here keeps the state steps and drops the tree ones.
reach_doc = YAML.safe_load(File.read(File.join(Smoke::SCENARIOS, 'settings-reach.yaml')))
reach_doc['steps'].reject! { |s| s.key?('expect') }
FileUtils.mkdir_p(File.join(Smoke::OUT, '.selftest-reach'))
reach_file = File.join(Smoke::OUT, '.selftest-reach', 'settings-reach.yaml')
File.write(reach_file, YAML.dump(reach_doc))
app_reach = FakeApp.new('settings_open' => false, 'settings_section' => 'general')
r = Runner.new(app_reach, MemoryDefaults.new, File.join(Smoke::OUT, '.selftest-reach', 'out'), io: StringIO.new, settle: 0, poll: 0.01, within: 0.05)
    .run_file(reach_file)
eq('settings reach scenario passes', [r['status'], r['reason']], ['pass', nil])
eq('settings reach scenario opens anchors and searches, then closes Settings', app_reach.actions,
   ['settings notch glow', 'settings watchers', 'settings watchers above-prompt', 'settings-search meters above',
    'settings-search glow',
    'settings-search percent', 'settings-search margins', 'close-settings'])
app_hidden = FakeApp.new('settings_open' => false, 'settings_section' => 'general')
def app_hidden.action(name, arg = nil)
  super
  @state_now['settings_anchor_visible'] = false if @state_now['settings_anchor']
end
r = Runner.new(app_hidden, MemoryDefaults.new, File.join(Smoke::OUT, '.selftest-reach', 'out'), io: StringIO.new, settle: 0, poll: 0.01, within: 0.05)
    .run_file(reach_file)
eq('settings reach fails when the section is off screen', r['status'], 'fail')
FileUtils.rm_rf(File.join(Smoke::OUT, '.selftest-reach'))
# Item 72, slice 4: demo mode on a fresh profile (no account, no numbers) fills the widget and the
# Desk and shows two sample accounts; off and the restore bring the fresh state back.
eq('demo block in the fixture', state['demo'].keys, %w[active widget_tiers desk_line notch_meters accounts usage_rows])
check('demo block holds only flags and counts', state['demo'].values.all? { |v| v == true || v == false || v.is_a?(Integer) })
fresh = { 'meters' => [], 'accounts_count' => 0, 'settings_open' => false, 'last_fetch' => nil, 'widget_visible' => false,
          'demo' => { 'active' => false, 'widget_tiers' => 0, 'desk_line' => false, 'notch_meters' => false,
                      'accounts' => 0, 'usage_rows' => 0 } }
demo_doc = YAML.safe_load(File.read(File.join(Smoke::SCENARIOS, 'demo-every-surface.yaml')))
demo_doc['steps'].reject! { |s| s.key?('expect') }
FileUtils.mkdir_p(File.join(Smoke::OUT, '.selftest-demo'))
demo_file = File.join(Smoke::OUT, '.selftest-demo', 'demo-every-surface.yaml')
File.write(demo_file, YAML.dump(demo_doc))
app_demo = FakeApp.new(fresh)
r = Runner.new(app_demo, MemoryDefaults.new, File.join(Smoke::OUT, '.selftest-demo', 'out'), io: StringIO.new, settle: 0, poll: 0.01, within: 0.05)
    .run_file(demo_file)
eq('demo scenario passes on a fresh profile', [r['status'], r['reason']], ['pass', nil])
eq('demo scenario turns demo on and off, then puts the fresh profile back', app_demo.actions,
   ['show-widget', 'demo on', 'usage meters', 'settings credentials', 'demo off', 'hide-widget', 'close-settings'])
eq('fresh profile back: no meters, demo off', [app_demo.state_now['meters'], app_demo.state_now['demo']['active']], [[], false])
# The restore turns demo mode off when a scenario leaves it on.
app_left = FakeApp.new(fresh)
app_left.action('demo', 'on')
eq('demo fills the Desk meters on a fresh profile', app_left.state_now['meters'].length, 1)
eq('demo left on goes off', Restore.plan(app_demo.state_now, app_left.state_now), [%w[demo off]])
eq('demo off before and after: nothing to do', Restore.plan(fresh, fresh), [])
# Demo mode never touches the real accounts: no step may add, remove or switch one.
check('demo scenario touches no account', File.read(File.join(Smoke::SCENARIOS, 'demo-every-surface.yaml')) !~ /do:\s*account/)
FileUtils.rm_rf(File.join(Smoke::OUT, '.selftest-demo'))
# Item 60: Arrange mode, flags and a layout string only; a scenario that leaves it on is cancelled.
eq('desk arrange keys', state['desk_arrange'].keys, %w[active changed working click_through bar_visible hidden])
eq('desk arrange in the fixture: off, clicks only where drawn, no bar',
   state['desk_arrange'].values_at('active', 'working', 'click_through', 'bar_visible'), [false, nil, 'drawn', false])
eq('desk arrange in the fixture: nothing hidden outside Arrange mode', state['desk_arrange']['hidden'], [])
eq('arrange mode a scenario left on is cancelled',
   Restore.plan(base, base.merge('desk_arrange' => { 'active' => true })), [%w[desk-arrange cancel]])
eq('arrange mode on before is left alone',
   Restore.plan(base.merge('desk_arrange' => { 'active' => true }), base.merge('desk_arrange' => { 'active' => true })), [])
app_ar = FakeApp.new
r = Runner.new(app_ar, MemoryDefaults.new, File.join(Smoke::OUT, '.selftest-ar'), io: StringIO.new, settle: 0, poll: 0.01, within: 0.05)
    .run_file(File.join(Smoke::SCENARIOS, 'desk-arrange.yaml'))
eq('desk arrange scenario passes', [r['status'], r['reason']], ['pass', nil])
eq('desk arrange scenario starts from Settings, hides and shows, cancels, then saves with done, Settings put back',
   app_ar.actions,
   ['settings deskLayout', 'desk-arrange start', 'desk-arrange test', 'desk-arrange hide', 'desk-arrange show',
    'desk-arrange cancel', 'desk-arrange start', 'desk-arrange test', 'desk-arrange done', 'settings notch'])
FileUtils.rm_rf(File.join(Smoke::OUT, '.selftest-ar'))
app_av = FakeApp.new
app_av.action('av-test', 'mic on')
eq('av-test fakes the mic', app_av.state_now['av_indicators']['mic'], true)
eq('watchers state never carries a title',
   state['watchers'], { 'count' => 0, 'states' => [], 'placements' => [], 'agents' => false, 'background' => false, 'intro' => false })
eq('camera light from a running camera is left alone',
   Restore.plan(base, base.merge('camera_light' => true, 'camera_in_use' => true)), [])

# --- Scenario runs against the fake app --------------------------------------------------------

out = File.join(Smoke::OUT, '.selftest')
FileUtils.rm_rf(out)
io = StringIO.new
app = FakeApp.new('settings_open' => false, 'settings_section' => 'general')
mem = MemoryDefaults.new({ [DOMAIN, 'alertSound'] => %w[string Glass] })
runner = Runner.new(app, mem, out, io: io, settle: 0, poll: 0.01, within: 0.05)

r = runner.run_file(File.join(FIXTURES, 'scenarios', 'pass.yaml'))
eq('pass scenario passes', [r['status'], r['reason']], ['pass', nil])
eq('pass scenario ran every step', r['steps'].map { |s| s['status'] }.uniq, ['pass'])
check('snap folder made', Dir.exist?(File.join(out, '01-pass', 'snap-08-notch-settings')))
eq('pass scenario defaults restored', [mem.read(DOMAIN, 'alertSound'), mem.read(DESK_DOMAIN, 'notchWings')], [%w[string Glass], nil])
eq('pass scenario actions, then restore', app.actions, ['settings notch', 'desk off', 'desk on', 'show-widget', 'close-settings'])
eq('app state back', [app.state_now['desk_enabled'], app.state_now['settings_open']], [true, false])

app2 = FakeApp.new
runner2 = Runner.new(app2, mem, out, io: io, settle: 0, poll: 0.01, within: 0.05)
r = runner2.run_file(File.join(FIXTURES, 'scenarios', 'fail.yaml'))
eq('fail scenario fails', r['status'], 'fail')
eq('fail scenario stops at the failing step', r['steps'].map { |s| s['status'] }, ['pass', 'pass', 'fail', 'not run'])
check('failure says why', r['steps'][2]['detail'].to_s.include?('meters.0.percent: expected 99, got 7'))
eq('fail scenario still restores defaults', mem.read(DOMAIN, 'alertSound'), %w[string Glass])
eq('fail scenario still restores the notch', app2.actions, ['notch on', 'notch off'])

app4 = FakeApp.new('theme' => 'obsidian')
runner4 = Runner.new(app4, mem, out, io: io, settle: 0, poll: 0.01, within: 0.05)
r = runner4.run_file(File.join(FIXTURES, 'scenarios', 'theme-fail.yaml'))
eq('theme scenario fails after picking a theme', [r['status'], app4.actions.first], ['fail', 'theme match-desk'])
eq('failed theme scenario puts the theme back', [app4.actions.last, app4.state_now['theme']], ['theme obsidian', 'obsidian'])

# The shipped geometry scenario passes on sound frames and fails on a dead click area.
geo = File.join(Smoke::SCENARIOS, 'desk-geometry.yaml')
app5 = FakeApp.new
r = Runner.new(app5, mem, out, io: io, settle: 0, poll: 0.01, within: 0.05).run_file(geo)
eq('desk geometry passes on sound frames', [r['status'], r['reason']], ['pass', nil])
dead = state['desk_frames'].map(&:dup)
dead[0]['frame'] = [0, 0, 0, 0]
app6 = FakeApp.new('desk_frames' => dead, 'desk_frames_ok' => false, 'desk_frames_problem' => 'meters frame empty')
r = Runner.new(app6, mem, out, io: io, settle: 0, poll: 0.01, within: 0.05).run_file(geo)
eq('desk geometry fails on a dead click area', r['status'], 'fail')
check('the failure names the problem', r['steps'][0]['detail'].to_s.include?('meters frame empty'))
app7 = FakeApp.new('desk_frames' => state['desk_frames'].reject { |f| f['kind'] == 'meter_row' })
r = Runner.new(app7, mem, out, io: io, settle: 0, poll: 0.01, within: 0.05).run_file(geo)
eq('desk geometry fails without a meter row', r['status'], 'fail')
app8 = FakeApp.new('desk_frames' => [])
r = Runner.new(app8, mem, out, io: io, settle: 0, poll: 0.01, within: 0.05).run_file(geo)
eq('desk geometry skips without the meters', r['status'], 'skip')

# Item 74: the per-seat counts pass with no seat, a lone seat or several, and fail without the keys.
seat = File.join(Smoke::SCENARIOS, 'per-seat-meters.yaml')
r = Runner.new(FakeApp.new, mem, out, io: io, settle: 0, poll: 0.01, within: 0.05).run_file(seat)
eq('per-seat counts pass with no seats', r['status'], 'pass')
r = Runner.new(FakeApp.new('snapshots' => 1, 'seats' => 1), mem, out, io: io, settle: 0, poll: 0.01, within: 0.05).run_file(seat)
eq('per-seat counts pass with a lone seat', r['status'], 'pass')
r = Runner.new(FakeApp.new('snapshots' => 2, 'seats' => 3), mem, out, io: io, settle: 0, poll: 0.01, within: 0.05).run_file(seat)
eq('per-seat counts pass with three seats', r['status'], 'pass')
r = Runner.new(FakeApp.new('seats' => nil), mem, out, io: io, settle: 0, poll: 0.01, within: 0.05).run_file(seat)
eq('per-seat counts fail without a count', r['status'], 'fail')

# Settings v2, slice 5: reset's dry run puts the plan in state.yaml, kinds and counts only, and
# the scenario runs it as a dry run and nothing else.
eq('no dry run in the fixture', state['reset_dry_run'], nil)
reset = File.join(Smoke::SCENARIOS, 'reset-dry-run.yaml')
app_reset = FakeApp.new
r = Runner.new(app_reset, mem, out, io: io, settle: 0, poll: 0.01, within: 0.05).run_file(reset)
eq('reset dry run passes', r['status'], 'pass')
eq('reset ran only as a dry run', app_reset.actions.grep(/\Areset/), ['reset --dry-run'])
plan = app_reset.state_now['reset_dry_run']
check('dry run holds no path or label', plan.to_s !~ %r{/|Personal|Work|\.claude})
eq('dry run runs Claude Code first and settings last', [plan['steps'].first['part'], plan['steps'].last['part']],
   %w[claude_code settings])
refused = begin
  FakeApp.new.action('reset', 'now')
  false
rescue Smoke::Failure
  true
end
check('reset refuses anything but the dry run', refused)

app3 = FakeApp.new('meters' => [])
runner3 = Runner.new(app3, mem, out, io: io, settle: 0, poll: 0.01, within: 0.05)
r = runner3.run_file(File.join(FIXTURES, 'scenarios', 'skip.yaml'))
eq('skip scenario skips with a reason', [r['status'], r['reason']], ['skip', 'no usage numbers yet (sign in first)'])
eq('skip runs nothing', app3.actions, [])
eq('summary', runner.report['summary'], { 'pass' => 1, 'fail' => 0, 'skip' => 0 })

# --- Install a widget pack from a file (spec 20, section 75) ----------------------------------

wff = File.join(Smoke::SCENARIOS, 'widget-from-file.yaml')
mem_wff = MemoryDefaults.new
mem_wff.write('com.626labs.sanduhr.desk', 'deskCompanionPack', 'string', 'earlier-pick')
app_wff = FakeApp.new
r = Runner.new(app_wff, mem_wff, out, io: io, settle: 0, poll: 0.01, within: 0.05).run_file(wff)
eq('widget-from-file scenario passes', r['status'], 'pass')
eq('widget-from-file names its zips from smoke/fixtures, absolute',
   app_wff.actions.grep(/\Awidget-from-file/),
   ["widget-from-file #{File.join(Smoke::FIXTURE_FILES, 'widget-packs/good-sprite.zip')}",
    "widget-from-file #{File.join(Smoke::FIXTURE_FILES, 'widget-packs/bad-no-license.zip')}"])
%w[good-sprite bad-no-license].each { |n| check("fixture zip #{n} is committed and small", File.size?(File.join(Smoke::FIXTURE_FILES, 'widget-packs', "#{n}.zip")).to_i.between?(1, 8192)) }
eq('the run takes the pack it installed out again', app_wff.actions.grep(/\Awidget-remove/), ['widget-remove good-sprite'])
eq('no pack left behind', app_wff.state_now['widgets']['installed'], [])
eq('the companion pick goes back', mem_wff.read('com.626labs.sanduhr.desk', 'deskCompanionPack'), %w[string earlier-pick])
eq('relative paths resolve for widget-from-file only', [Runner.resolve_arg('widget-from-file', 'x/a.zip'), Runner.resolve_arg('theme', 'x/a.zip')],
   [File.join(Smoke::FIXTURE_FILES, 'x/a.zip'), 'x/a.zip'])
eq('an absolute path is left alone', Runner.resolve_arg('widget-from-file', '/tmp/a.zip'), '/tmp/a.zip')
with_pack = base.merge('widgets' => { 'installed' => [{ 'id' => 'a', 'kind' => 'sprite', 'source' => 'local' },
                                                      { 'id' => 'b', 'kind' => 'theme', 'source' => 'catalog' }] })
eq('restore removes only made-here packs that are new', Restore.plan(base.merge('widgets' => { 'installed' => [] }), with_pack), [['widget-remove', 'a']])
eq('restore leaves packs that were there before', Restore.plan(with_pack, with_pack), [])
eq('restore with no widgets section is quiet', Restore.plan(base, base), [])
refused_wff = [['widget-from-file', 'pack.zip'], ['widget-from-file', '/tmp/pack.png'], ['widget-remove', 'not-there']].map do |name, arg|
  FakeApp.new.action(name, arg)
  false
rescue Smoke::Failure
  true
end
eq('the hooks refuse a relative path, a non-zip and an id that is not installed', refused_wff, [true, true, true])

# --- Shipped scenarios parse and use known steps -----------------------------------------------

Dir[File.join(Smoke::SCENARIOS, '*.yaml')].sort.each do |f|
  doc = YAML.safe_load(File.read(f))
  name = File.basename(f)
  check("#{name}: has name and steps", doc.is_a?(Hash) && doc['name'].is_a?(String) && doc['steps'].is_a?(Array))
  Array(doc['needs']).each { |n| check("#{name}: known need #{n}", %w[desk notch credentials widget meters].include?(n)) }
  Array(doc['steps']).each_with_index do |s, i|
    kinds = s.is_a?(Hash) ? s.keys & Runner::STEP_KINDS : []
    check("#{name}: step #{i + 1} has one known kind", kinds.length == 1)
    next unless kinds == ['do']
    known = %w[show-widget hide-widget settings settings-link settings-search close-settings refresh test-alert pulse tool desk notch notch-pill just-the-desk setup sources notify drawers camera-light glow look theme demo account usage whats-new close-whats-new tour tour-step close-tour watch-test launcher-test av-test message-editor desk-arrange hot-key reset mods-config widget-from-file widget-remove]
    check("#{name}: step #{i + 1} action #{s['do']}", known.include?(s['do']))
  end
end
# Item 32: a smoke run must never wipe real credentials, so no step may sign out.
check('no scenario signs out', Dir[File.join(Smoke::SCENARIOS, '*.yaml')].none? { |f| File.read(f) =~ /do:\s*sign[-_ ]?out/i })
# Item 36: a smoke run works on the real accounts, so no scenario adds, removes, renames, signs
# out or even switches one.
check('no scenario touches accounts', Dir[File.join(Smoke::SCENARIOS, '*.yaml')].none? { |f| File.read(f) =~ /do:\s*(account|add|remove|rename)/i })
# Settings v2, slice 5: a smoke run never resets for real; every reset step is the dry run.
Dir[File.join(Smoke::SCENARIOS, '*.yaml')].each do |f|
  Array(YAML.safe_load(File.read(f))['steps']).each do |s|
    next unless s.is_a?(Hash) && s['do'] == 'reset'
    check("#{File.basename(f)}: reset only as a dry run", %w[--dry-run dry-run].include?(s['arg']))
  end
end
check('scenarios exist',Dir[File.join(Smoke::SCENARIOS, '*.yaml')].length >= 8)

# --- Gallery -----------------------------------------------------------------------------------

page = Html.write(out)
html = File.read(page)
check('gallery lists snapshots', html.include?('snap-08-notch-settings') && html.include?('Extend the camera notch'))
check('gallery escapes', Html.esc('<a&"b">') == '&lt;a&amp;&quot;b&quot;&gt;')
FileUtils.rm_rf(out)
Dir.rmdir(Smoke::OUT) if Dir.exist?(Smoke::OUT) && Dir.empty?(Smoke::OUT)

if $failures.zero?
  puts "selftest: #{$checks} checks passed"
  exit 0
else
  puts "selftest: #{$failures} of #{$checks} checks failed"
  exit 1
end

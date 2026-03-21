module SearchesHelper
  FLOOR_LABELS = {
    "SS" => "Sótano", "SM" => "Semisótano", "BJ" => "Bajo",
    "EN" => "Entresuelo", "SO" => "Sobreático", "AT" => "Ático",
    "TE" => "Terraza", "ME" => "Mezzanine"
  }.freeze

  DOOR_LABELS = {
    "DR" => "Dcha.", "IZ" => "Izda.", "CT" => "Centro",
    "DC" => "Dcha. Ctr.", "CI" => "Ctr. Izda."
  }.freeze

  def floor_label(code)
    return "" if code.blank?
    FLOOR_LABELS[code.upcase] || (code.to_i > 0 ? "#{code.to_i}ª" : code)
  end

  def door_label(code)
    return "" if code.blank?
    DOOR_LABELS[code.upcase] || code
  end

  def street_line(address)
    return address if address.blank?
    parts = address.split(",")
    [ parts[0], parts[1] ].map(&:presence).compact.join(", ")
  end

  # Converts any BDNS date string to DD/MM/YYYY Spanish format.
  # Returns the original string unchanged if it can't be parsed as a date.
  def format_bdns_date(raw)
    return raw if raw.blank?
    str = raw.to_s.strip

    date = if str.match?(/\A\d{4}-\d{2}-\d{2}\z/)
             Date.parse(str) rescue nil
    elsif (m = str.match(/\b(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4})\b/))
             Date.new(m[3].to_i, m[2].to_i, m[1].to_i) rescue nil
    end

    date ? date.strftime("%d/%m/%Y") : raw
  end

  # Formats a Catastro participation coefficient string (e.g. "3,200000") to 2 decimal places.
  def format_coefficient(raw)
    return raw if raw.blank?
    num = raw.to_s.tr(",", ".").to_f
    num.zero? ? raw : "#{format('%.2f', num).tr('.', ',')} %"
  rescue ArgumentError
    raw
  end

  def catastro_row(label, value, copy: false, hint: nil)
    return "" if value.blank?
    content_tag(:div, class: "flex flex-col") do
      content_tag(:dt, class: "flex items-center gap-1") do
        content_tag(:span, label, class: "text-xs text-slate-400 font-medium uppercase tracking-wide") +
        (hint ? hint_icon(hint) : "".html_safe)
      end +
      content_tag(:dd, class: "flex items-center gap-2 mt-0.5") do
        content_tag(:span, value.to_s, class: "text-sm text-slate-800 font-medium") +
        (copy ? copy_button(value.to_s) : "".html_safe)
      end
    end
  end

  private

  def hint_icon(text)
    content_tag(:span, class: "relative group/hint") do
      content_tag(:span, "ⓘ",
        class: "text-xs text-slate-300 hover:text-slate-500 cursor-help leading-none select-none") +
      content_tag(:span, text,
        class: "pointer-events-none invisible group-hover/hint:visible opacity-0 group-hover/hint:opacity-100 " \
               "transition-opacity duration-150 absolute bottom-full left-1/2 -translate-x-1/2 mb-2 " \
               "w-56 bg-slate-700 text-white text-xs rounded-lg px-3 py-2 z-20 font-normal normal-case tracking-normal shadow-lg")
    end
  end

  def copy_button(value)
    content_tag(:button, type: "button",
      data: { controller: "clipboard", action: "click->clipboard#copy" },
      class: "shrink-0 text-slate-300 hover:text-blue-500 transition-colors",
      title: "Copiar") do
      content_tag(:span, data: { clipboard_target: "source", value: value }) do
        # Copy icon (default)
        content_tag(:svg, data: { clipboard_target: "icon" },
          class: "w-4 h-4", fill: "none", stroke: "currentColor", viewBox: "0 0 24 24") do
          tag(:path, stroke_linecap: "round", stroke_linejoin: "round", stroke_width: "2",
            d: "M8 16H6a2 2 0 01-2-2V6a2 2 0 012-2h8a2 2 0 012 2v2m-6 12h8a2 2 0 002-2v-8a2 2 0 00-2-2h-8a2 2 0 00-2 2v8a2 2 0 002 2z")
        end +
        # Check icon (shown after copy)
        content_tag(:svg, data: { clipboard_target: "check" },
          class: "w-4 h-4 hidden text-green-500", fill: "none", stroke: "currentColor", viewBox: "0 0 24 24") do
          tag(:path, stroke_linecap: "round", stroke_linejoin: "round", stroke_width: "2.5", d: "M5 13l4 4L19 7")
        end
      end
    end
  end
end

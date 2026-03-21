class SearchesController < ApplicationController
  def index
    @provinces = catastro.provinces
  end

  def municipalities
    render json: catastro.municipalities(params[:province].to_s.strip)
  end

  def street_suggestions
    q         = params[:q].to_s.strip
    provincia = params[:provincia].to_s.strip
    municipio = params[:municipio].to_s.strip

    if q.length < 2 || provincia.blank? || municipio.blank?
      render json: [] and return
    end

    suggestions = Adapters::CartociudadAdapter.new.suggest_streets(
      query:     q,
      provincia: provincia,
      municipio: municipio
    )
    render json: suggestions
  end

  def search
    input  = search_input_from(params)
    errors = validate(input)

    if errors.any?
      @errors    = errors
      @provinces = catastro.provinces
      assign_form_ivars(input)
      return render :index, status: :unprocessable_entity
    end

    properties = UseCases::SearchProperties.new(catastro_port: catastro).call(**input.except(:muni_code))

    if properties.size == 1
      redirect_to property_path(properties.first.rc,
        provincia: input[:provincia], municipio: input[:municipio], muni_code: input[:muni_code])
    else
      redirect_to search_results_path(**input)
    end
  rescue UseCases::CatastroTimeoutError
    @errors    = [ t("searches.errors.catastro_timeout") ]
    @provinces = catastro.provinces
    assign_form_ivars(search_input_from(params))
    render :index, status: :unprocessable_entity
  rescue UseCases::CatastroError => e
    @errors    = [ t("searches.errors.catastro_prefix", detail: e.message) ]
    @provinces = catastro.provinces
    assign_form_ivars(search_input_from(params))
    render :index, status: :unprocessable_entity
  end

  def search_rc
    rc = params[:rc].to_s.strip.upcase.gsub(/\s+/, "")

    if rc.blank? || rc.length != 20
      @errors     = [ t("searches.errors.invalid_rc") ]
      @rc_input   = params[:rc]
      @active_tab = "rc"
      @provinces  = catastro.provinces
      return render :index, status: :unprocessable_entity
    end

    property = catastro.property_details_by_rc(rc: rc)

    if property.is_a?(Domain::Property)
      redirect_to property_path(property.rc,
        provincia: property.province,
        municipio: property.municipality)
    else
      @errors     = [ t("searches.errors.rc_not_found", rc: rc) ]
      @rc_input   = params[:rc]
      @active_tab = "rc"
      @provinces  = catastro.provinces
      render :index, status: :unprocessable_entity
    end
  end

  def results
    @provincia = params[:provincia].to_s.strip
    @municipio = params[:municipio].to_s.strip
    @muni_code = params[:muni_code].presence

    all_properties = UseCases::SearchProperties.new(catastro_port: catastro).call(
      provincia: @provincia, municipio: @municipio,
      tipo_via:  params[:tipo_via].to_s.strip.upcase,
      calle:     params[:calle].to_s.strip,
      numero:    params[:numero].to_s.strip,
      bloque:    params[:bloque].presence,
      escalera:  params[:escalera].presence,
      planta:    params[:planta].presence,
      puerta:    params[:puerta].presence
    )

    @total_count   = all_properties.size
    @all_floors    = all_properties.map(&:floor).map(&:presence).compact.uniq.sort
    @all_doors     = all_properties.map(&:door).map(&:presence).compact.uniq.sort
    @properties    = Kaminari.paginate_array(all_properties).page(params[:page]).per(25)
  rescue UseCases::CatastroTimeoutError
    flash[:alert] = t("searches.errors.catastro_timeout")
    redirect_to root_path
  rescue UseCases::CatastroError
    flash[:alert] = t("searches.errors.catastro_not_found")
    redirect_to root_path
  end

  def show
    @rc        = params[:id].to_s.upcase
    @provincia = params[:provincia].to_s.strip
    @municipio = params[:municipio].to_s.strip

    @property = UseCases::GetPropertyDetails.new(catastro_port: catastro).call(
      rc: @rc, provincia: @provincia, municipio: @municipio
    )

    muni_code = params[:muni_code].presence || resolve_muni_code(@municipio, @provincia)

    if muni_code && @property.surface_area.to_i > 0
      @price_estimate = UseCases::EstimatePropertyPrice.new(
        mitma_port:   Adapters::MitmaPriceRepository.new,
        serpavi_port: Adapters::SerpaviPriceRepository.new,
        ipv_port:     Adapters::IneIpvAdapter.new
      ).call(
        municipality_code: muni_code,
        surface_area:      @property.surface_area,
        municipality_name: @municipio
      )
    end

    if muni_code
      @price_trend = UseCases::GetPriceTrend.new(
        mitma_port:   Adapters::MitmaPriceRepository.new,
        serpavi_port: Adapters::SerpaviPriceRepository.new
      ).call(municipality_code: muni_code, municipality_name: @municipio)
    end

    @subsidies = UseCases::FindSubsidies.new(bdns_port: Adapters::BdnsApiAdapter.new)
                                        .call(
                                          province_name:     @provincia,
                                          municipality_name: @property.is_a?(Domain::Property) ? @property.municipality : nil
                                        )

    if params[:calle].present? && params[:numero].present?
      @back_to_results = search_results_path(
        provincia: @provincia, municipio: @municipio, muni_code: params[:muni_code],
        tipo_via:  params[:tipo_via],  calle:    params[:calle],
        numero:    params[:numero],    bloque:   params[:bloque],
        escalera:  params[:escalera],  planta:   params[:planta],
        puerta:    params[:puerta]
      )
    end
  rescue UseCases::PropertyNotFoundError
    flash[:alert] = t("searches.errors.property_not_found", rc: @rc)
    redirect_to root_path
  end

  def subsidy_detail
    num_conv  = params[:num_conv].to_s.strip
    @num_conv = num_conv
    @detail   = Adapters::BdnsApiAdapter.new.convocatoria_detail(num_conv: num_conv)
    render layout: false
  end

  private

  def catastro
    @catastro ||= Adapters::CatastroApiAdapter.new
  end

  def search_input_from(params)
    {
      provincia: params[:provincia].to_s.strip,
      municipio: params[:municipio].to_s.strip,
      muni_code: params[:muni_code].to_s.strip.presence,
      tipo_via:  params[:tipo_via].to_s.strip.upcase,
      calle:     params[:calle].to_s.strip,
      numero:    params[:numero].to_s.strip,
      bloque:    params[:bloque].presence,
      escalera:  params[:escalera].presence,
      planta:    params[:planta].presence,
      puerta:    params[:puerta].presence
    }
  end

  def validate(input)
    [].tap do |errors|
      errors << t("searches.errors.blank_provincia") if input[:provincia].blank?
      errors << t("searches.errors.blank_municipio") if input[:municipio].blank?
      errors << t("searches.errors.blank_calle")     if input[:calle].blank?
      errors << t("searches.errors.blank_numero")    if input[:numero].blank?
    end
  end

  def assign_form_ivars(input)
    input.each { |key, value| instance_variable_set(:"@#{key}", value) }
  end

  def resolve_muni_code(municipio, provincia)
    catastro.municipalities(provincia)
            .find { |m| m[:name].casecmp?(municipio) }
            &.dig(:ine_code)
  end
end

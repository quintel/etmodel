FactoryBot.define do
  factory :api_area, class: Engine::Area do
    area { 'nl2023' }
    area_code { 'nl2023' }
    analysis_year { 2023 }
    group { 'country' }
  end
end

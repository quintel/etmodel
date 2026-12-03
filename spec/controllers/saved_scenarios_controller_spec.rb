require 'rails_helper'

describe SavedScenariosController, vcr: true do
  render_views

  let(:scenario_mock) { ete_scenario_mock }
  let(:client) { Faraday.new(url: 'http://et.engine') }
  let(:user) { FactoryBot.create :user }
  let(:admin) { FactoryBot.create :admin }

  before do
    allow(FetchAPIScenario).to receive(:call).and_return(ServiceResult.success(ete_scenario_mock))
    allow(CreateAPIScenario).to receive(:call).and_return(ServiceResult.success(ete_scenario_mock))
  end

  context 'a regular user' do
    before do
      session[:setting] = Setting.new
    end

    describe 'GET load' do
      let(:saved_scenario_base_params) do
        {
          title: 'Test',
          scenario_id: 10,
          area_code: 'nl',
          end_year: 2050,
          private: false
        }
      end

      let(:saved_scenario) do
        SavedScenario.from_params(saved_scenario_base_params)
      end

      before do
        allow(FetchSavedScenario).to receive(:call).and_return(
          ServiceResult.success(saved_scenario)
        )
      end

      context 'when user is a collaborator' do
        let(:saved_scenario) do
          SavedScenario.from_params(
            saved_scenario_base_params.merge(
              saved_scenario_users: [
                { user_id: user.id, role: 'scenario_collaborator' }
              ]
            )
          )
        end

        before do
          sign_in user
          get(:load, params: { id: 12, scenario_id: 10, granted: 1 })
        end

        it { expect(response).to redirect_to play_path }

        it 'sets the active saved scenario id' do
          expect(session[:setting].active_saved_scenario_id).to eq(12)
        end

        it 'sets the api session id' do
          expect(session[:setting].api_session_id).to eq(ete_scenario_mock.id)
        end
      end

      context 'when user is a viewer' do
        let(:saved_scenario) do
          SavedScenario.from_params(
            saved_scenario_base_params.merge(
              saved_scenario_users: [
                { user_id: user.id, role: 'scenario_viewer' }
              ]
            )
          )
        end

        before do
          sign_in user
          get(:load, params: { id: 12, granted: 1 })
        end

        it { expect(response).to redirect_to play_path }

        it 'does not set the active saved scenario id' do
          expect(session[:setting].active_saved_scenario_id).to be_nil
        end
      end

      context 'when user has no permissions' do
        before do
          get(:load, params: { id: 12})
        end

        it { expect(response).to redirect_to play_path }

        it 'sets the title' do
          expect(session[:setting].active_scenario_title).to eq('Test')
        end
      end

      context 'when user has no permissions and scenario is private' do
        let(:saved_scenario) do
          SavedScenario.from_params(
            saved_scenario_base_params.merge(private: true)
          )
        end

        before do
          get(:load, params: { id: 12})
        end

        it 'redirects to play path with unauthorized message' do
          expect(response).to redirect_to root_path
          expect(flash[:alert]).to eq(I18n.t('scenario.unauthorized'))
        end
      end

      context 'when authentication is required' do
        before do
          get :load, params: { id: 12, scenario_id: 10, current_user: 'true' }
        end

        it 'returns forbidden status' do
          expect(response).to have_http_status(:forbidden)
        end
      end

      context 'when the saved scenario fails to load' do
        before do
          sign_in user
          allow(FetchSavedScenario).to receive(:call).and_return(
            ServiceResult.failure('Saved scenario not found')
          )
          get(:load, params: { id: 12, scenario_id: 10 })
        end

        it 'redirects to root with error message' do
          expect(response).to redirect_to(root_path)
          expect(flash[:alert]).to eq(I18n.t('scenario.cannot_load'))
        end
      end

      context 'when the scenario is already active' do
        let(:saved_scenario) do
          SavedScenario.from_params(
            saved_scenario_base_params.merge(
              saved_scenario_users: [
                { user_id: user.id, role: 'scenario_collaborator' }
              ]
            )
          )
        end

        before do
          sign_in user
          session[:setting].active_saved_scenario_id = 12
          session[:setting].preset_scenario_id = 10
          session[:setting].api_session_id = 100_000
          get(:load, params: { id: 12, scenario_id: 10 })
        end

        it { expect(response).to redirect_to play_path }

        it 'does not update the scenario (session) id' do
          expect(session[:setting].api_session_id).to eq(100_000)
        end

        it 'updates the scenario title' do
          expect(session[:setting].active_scenario_title).to eq('Test')
        end
      end
    end
  end

  describe 'GET new' do
    before do
      session[:setting] = Setting.new
      session[:setting].api_session_id = 100_000
    end

    it 'renders the new saved scenario form' do
      sign_in(user)
      get :new

      expect(response).to be_ok
    end

    it 'renders the cannot-save page when no scenario is in progress' do
      session[:setting].api_session_id = nil
      sign_in(user)
      get :new, params: { inline: true }

      expect(response).to have_http_status(:bad_request)
    end
  end

  describe 'POST create' do
    before do
      sign_in(user)
      session[:setting] = Setting.new

      allow(CreateAPIScenario).to receive(:call).and_return(
        ServiceResult.success(Engine::Scenario.new(
          attributes_for(:engine_scenario, id: 999, area_code: 'nl', end_year: 2050)
        ))
      )
      allow(CreateSavedScenario).to receive(:call).and_return(
        ServiceResult.success({ 'id' => 12 })
      )
    end

    context 'with valid attributes' do
      let(:request) do
        session[:setting] = Setting.new

        post :create, params: {
          saved_scenario: { title: 'My first scenario', scenario_id: 1 }
        }
      end

      it 'creates a new SavedScenario' do
        request
        expect(session[:setting][:active_saved_scenario_id]).to eq(12)
      end

      it 'sets the scenario ID' do
        request
        expect(session[:setting][:api_session_id]).to eq(999)
      end

      it 'redirect to the scenario' do
        expect(request).to redirect_to(play_path)
      end
    end

    context 'with valid attributes as JSON' do
      let(:request) do
        post :create, format: :json, params: {
          saved_scenario: { title: 'My first scenario', scenario_id: 1 }
        }
      end

      it 'returns where to go next' do
        request
        expect(response.parsed_body).to eq('redirect_to' => play_path)
      end
    end

    context 'when MyETM refuses the save, as JSON' do
      let(:request) do
        post :create, format: :json, params: {
          saved_scenario: { title: 'My first scenario', scenario_id: 1 }
        }
      end

      before do
        allow(CreateSavedScenario).to receive(:call).and_return(ServiceResult.failure('Scenario is invalid'))
      end

      it 'returns unprocessable entity' do
        request
        expect(response).to have_http_status(:unprocessable_content)
      end

      it 'returns the message to show' do
        request
        expect(response.parsed_body).to eq('error' => I18n.t('scenario.cannot_save'))
      end

      it 'keeps the current scenario' do
        expect { request }.not_to(change { session[:setting][:api_session_id] })
      end
    end

    context 'when ETEngine cannot copy the scenario, as JSON' do
      let(:request) do
        post :create, format: :json, params: {
          saved_scenario: { title: 'My first scenario', scenario_id: 1 }
        }
      end

      before do
        allow(CreateAPIScenario).to receive(:call).and_return(ServiceResult.failure('Not found'))
      end

      it 'returns unprocessable entity' do
        request
        expect(response).to have_http_status(:unprocessable_content)
      end

      it 'does not save the scenario in MyETM' do
        request
        expect(CreateSavedScenario).not_to have_received(:call)
      end
    end

    context 'with invalid attributes' do
      let(:request) do
        post :create, params: {
          saved_scenario: { scenario_id: 1, title: "" }
        }
      end

      before do
        allow(CreateSavedScenario).to receive(:call).and_return(
          ServiceResult.failure('Title cannot be blank')
        )
      end

      it 'does not redirect' do
        expect(request).not_to redirect_to(play_path)
      end

      it 'does not create a new ApiScenario' do
        expect { request }.not_to(change { session[:setting][:api_session_id] })
      end

      it 'returns a meaningful error' do
        request
        expect(flash[:alert]).not_to be_nil
      end
    end
  end

  describe 'PUT update' do
    subject(:make_request) do
      put :update, format: :json, params: {
        id: 12,
        scenario_id: 1,
        title: 'Some new title'
      }
    end

    context 'when UpdateSavedScenario succeeds' do
      before do
        allow(UpdateSavedScenario).to receive(:call).and_return(
          ServiceResult.success(saved_scenario: scenario_mock)
        )
      end

      it 'returns a JSON response with the new api_session_id' do
        allow(CreateAPIScenario).to receive(:call).and_return(
          ServiceResult.success(scenario_mock)
        )

        make_request
        body = JSON.parse(response.body)

        expect(body['api_session_id']).to eq('123')
        expect(response).to be_successful
      end

      it 'does not change the scenario title if not handled in UpdateSavedScenario' do
        make_request
        expect(scenario_mock.title).to eq('title')
      end
    end

    context 'when UpdateSavedScenario fails' do
      before do
        session[:setting] = Setting.new
        session[:setting].api_session_id = 1
        allow(UpdateSavedScenario).to receive(:call).and_return(
          ServiceResult.failure('Some error')
        )
      end

      it 'returns an error response' do
        make_request
        expect(response.status).to eq(422)
      end

      it 'keeps the current scenario' do
        expect { make_request }.not_to(change { session[:setting].api_session_id })
      end
    end

    context 'when ETEngine cannot copy the scenario' do
      before do
        allow(UpdateSavedScenario).to receive(:call)
        allow(CreateAPIScenario).to receive(:call).and_return(ServiceResult.failure('Not found'))
      end

      it 'returns an error response' do
        make_request
        expect(response.status).to eq(422)
      end

      it 'does not save the scenario in MyETM' do
        make_request
        expect(UpdateSavedScenario).not_to have_received(:call)
      end
    end
  end
end

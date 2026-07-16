# frozen_string_literal: true

Feedback::Engine.routes.draw do
  resources :reports, only: %i[new create]
  post "webhook", to: "webhooks#github"
end

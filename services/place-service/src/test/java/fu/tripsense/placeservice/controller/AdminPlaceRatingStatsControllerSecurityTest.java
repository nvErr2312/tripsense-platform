package fu.tripsense.placeservice.controller;

import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.user;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import fu.tripsense.placeservice.config.SecurityConfig;
import fu.tripsense.placeservice.dto.AdminPlaceRatingStatsDto;
import fu.tripsense.placeservice.security.JwtAuthenticationFilter;
import fu.tripsense.placeservice.security.JwtService;
import fu.tripsense.placeservice.service.AdminPlaceRatingStatsService;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.context.annotation.Import;
import org.springframework.mock.web.MockServletContext;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.support.AnnotationConfigWebApplicationContext;
import org.springframework.web.servlet.config.annotation.EnableWebMvc;

class AdminPlaceRatingStatsControllerSecurityTest {

  private AnnotationConfigWebApplicationContext context;
  private MockMvc mvc;

  @BeforeEach
  void setUp() {
    context = new AnnotationConfigWebApplicationContext();
    context.setServletContext(new MockServletContext());
    context.register(Config.class);
    context.refresh();
    mvc = MockMvcBuilders.webAppContextSetup(context).apply(springSecurity()).build();
  }

  @AfterEach
  void close() {
    context.close();
  }

  @Test
  void ratingStatsRequiresAdminRole() throws Exception {
    AdminPlaceRatingStatsService service = context.getBean(AdminPlaceRatingStatsService.class);
    mvc.perform(get("/api/places/admin/rating-stats")).andExpect(status().isUnauthorized());
    mvc.perform(get("/api/places/admin/rating-stats").with(user("traveler").roles("USER")))
        .andExpect(status().isForbidden());
    verifyNoInteractions(service);
  }

  @Test
  void adminCanLoadPlaceRatingStats() throws Exception {
    AdminPlaceRatingStatsService service = context.getBean(AdminPlaceRatingStatsService.class);
    when(service.getRatingStats())
        .thenReturn(new AdminPlaceRatingStatsDto(44L, 4.62, 30L, 12L, 2L, 0L, 0L, true));

    mvc.perform(get("/api/places/admin/rating-stats").with(user("admin").roles("ADMIN")))
        .andExpect(status().isOk())
        .andExpect(header().string("Cache-Control", "no-store"))
        .andExpect(jsonPath("$.success").value(true))
        .andExpect(jsonPath("$.data.totalRatedPlaces").value(44))
        .andExpect(jsonPath("$.data.averageRating").value(4.62))
        .andExpect(jsonPath("$.data.fiveStarCount").value(30))
        .andExpect(jsonPath("$.data.fourStarCount").value(12))
        .andExpect(jsonPath("$.data.threeStarCount").value(2))
        .andExpect(jsonPath("$.data.cloudinaryBackedOnly").value(true));

    verify(service).getRatingStats();
  }

  @Configuration
  @EnableWebMvc
  @Import({SecurityConfig.class, GlobalExceptionHandler.class})
  static class Config {
    @Bean
    AdminPlaceRatingStatsService adminPlaceRatingStatsService() {
      return mock(AdminPlaceRatingStatsService.class);
    }

    @Bean
    AdminPlaceRatingStatsController adminPlaceRatingStatsController(
        AdminPlaceRatingStatsService service) {
      return new AdminPlaceRatingStatsController(service);
    }

    @Bean
    JwtAuthenticationFilter jwtFilter() {
      return new JwtAuthenticationFilter(mock(JwtService.class));
    }
  }
}


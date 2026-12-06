package fu.tripsense.tripservice.livelocation;

import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import fu.tripsense.tripservice.exception.GlobalExceptionHandler;
import fu.tripsense.tripservice.livelocation.LiveLocationDtos.RouteEntry;
import fu.tripsense.tripservice.livelocation.LiveLocationDtos.RoutesResponse;
import fu.tripsense.tripservice.security.CurrentUserProvider;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

@ExtendWith(MockitoExtension.class)
class LiveRouteControllerTest {

  @Mock private RoutePathService service;
  @Mock private CurrentUserProvider currentUserProvider;

  private MockMvc mockMvc;
  private final UUID userId = UUID.randomUUID();
  private final UUID tripId = UUID.randomUUID();
  private final String url = "/api/trips/" + tripId + "/live-location/routes";

  @BeforeEach
  void setUp() {
    when(currentUserProvider.userId()).thenReturn(userId);
    mockMvc =
        MockMvcBuilders.standaloneSetup(new LiveRouteController(service, currentUserProvider))
            .setControllerAdvice(new GlobalExceptionHandler())
            .build();
  }

  @Test
  @DisplayName("the user comes from the token and the answer is wrapped in the standard envelope")
  void returnsRoutes() throws Exception {
    UUID member = UUID.randomUUID();
    when(service.routes(userId, tripId))
        .thenReturn(
            new RoutesResponse(
                Instant.parse("2026-12-06T10:00:00Z"),
                UUID.randomUUID(),
                "moto",
                List.of(
                    new RouteEntry(
                        member,
                        "ROUTE",
                        1234.0,
                        321.0,
                        Instant.parse("2026-12-06T10:00:00Z"),
                        16.07,
                        108.22,
                        List.of(List.of(108.22, 16.07), List.of(108.22, 16.06))))));

    mockMvc
        .perform(get(url))
        .andExpect(status().isOk())
        .andExpect(jsonPath("$.success").value(true))
        .andExpect(jsonPath("$.data.mode").value("moto"))
        .andExpect(jsonPath("$.data.routes[0].userId").value(member.toString()))
        .andExpect(jsonPath("$.data.routes[0].source").value("ROUTE"))
        .andExpect(jsonPath("$.data.routes[0].path[0][0]").value(108.22));
  }

  @Test
  @DisplayName("errors keep their stable code")
  void errorsKeepTheirCode() throws Exception {
    when(service.routes(userId, tripId)).thenThrow(LiveLocationException.disabled());
    mockMvc
        .perform(get(url))
        .andExpect(status().isNotFound())
        .andExpect(jsonPath("$.code").value("FEATURE_DISABLED"));
  }
}

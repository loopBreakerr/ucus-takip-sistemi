using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using Microsoft.OpenApi;
using UcusTakip.Api.Services;
using UcusTakip.Data;
using UcusTakip.Data.Entities;

var builder = WebApplication.CreateBuilder(args);

// Add services to the container.

builder.Services.AddControllers();
// Learn more about configuring OpenAPI at https://aka.ms/aspnet/openapi
builder.Services.AddOpenApi();
builder.Services.AddSwaggerGen(options =>
{
    options.AddSecurityDefinition("Bearer", new OpenApiSecurityScheme
    {
        Type = SecuritySchemeType.Http,
        Scheme = "bearer",
        BearerFormat = "JWT",
        Description = "Giriş yanıtındaki token değerini yapıştırın."
    });
    options.AddSecurityRequirement(document => new OpenApiSecurityRequirement
    {
        [new OpenApiSecuritySchemeReference("Bearer", document)] = []
    });
});

// ADSB.lol yakındaki uçaklar: adres Adsb:BaseUrl ayarından gelir (sağlayıcı kod değişmeden değişebilir).
var adsbBaseUrl = new Uri("https://api.adsb.lol/");
using (var adsbLoggerFactory = LoggerFactory.Create(b => b.AddConsole()))
{
    var configured = builder.Configuration["Adsb:BaseUrl"];
    if (!string.IsNullOrWhiteSpace(configured))
    {
        // Sonuna "/" eklenir ki göreli yollar (v2/...) taban yola doğru eklensin.
        if (Uri.TryCreate(configured.Trim().TrimEnd('/') + "/", UriKind.Absolute, out var parsed)
            && (parsed.Scheme == Uri.UriSchemeHttps || parsed.Scheme == Uri.UriSchemeHttp))
            adsbBaseUrl = parsed;
        else
            adsbLoggerFactory.CreateLogger("Adsb").LogWarning("Adsb:BaseUrl geçersiz; varsayılan adres kullanılıyor.");
    }
}
builder.Services.AddMemoryCache();
builder.Services.AddHttpClient<AdsbLolClient>(client =>
{
    client.BaseAddress = adsbBaseUrl;
    client.Timeout = TimeSpan.FromSeconds(10);
    client.DefaultRequestHeaders.UserAgent.ParseAdd("UcusTakip/1.0");
});
builder.Services.AddTransient<NearbyAircraftService>();

// Uçuş fiyat sağlayıcısı: Flights:Provider = "Simulated" (varsayılan) ya da "SerpApi".
// SerpApi seçili ama SerpApi:Key yoksa API çökmez, simüle sağlayıcıya düşer.
var useSerpApi = false;
using (var providerLoggerFactory = LoggerFactory.Create(b => b.AddConsole()))
{
    var providerLogger = providerLoggerFactory.CreateLogger("UcusSaglayici");
    var providerName = builder.Configuration["Flights:Provider"];

    if (string.Equals(providerName, "SerpApi", StringComparison.OrdinalIgnoreCase))
    {
        if (string.IsNullOrWhiteSpace(builder.Configuration["SerpApi:Key"]))
            providerLogger.LogWarning("Flights:Provider=SerpApi seçili ama SerpApi:Key tanımlı değil; simüle sağlayıcıya düşülüyor.");
        else
            useSerpApi = true;
    }
    else if (!string.IsNullOrWhiteSpace(providerName)
             && !string.Equals(providerName, "Simulated", StringComparison.OrdinalIgnoreCase))
    {
        providerLogger.LogWarning("Bilinmeyen Flights:Provider değeri '{Provider}'; simüle sağlayıcı kullanılıyor.", providerName);
    }
}

// Simüle sağlayıcı alarm kontrolünde de kullanılır; geçici sahte fiyatlar bellekte tutulur.
builder.Services.AddSingleton<PriceOverrideStore>();
builder.Services.AddSingleton<SimulatedPriceProvider>();

if (useSerpApi)
{
    // Zincir: önbellek (Flights:CacheHours, varsayılan 24) → aylık kota (Flights:MonthlyLimit, varsayılan 200) → SerpApi → simüle yedek.
    var monthlyLimit = Math.Max(0, builder.Configuration.GetValue<int?>("Flights:MonthlyLimit") ?? 200);
    var cacheHours = Math.Max(0, builder.Configuration.GetValue<double?>("Flights:CacheHours") ?? 24);

    builder.Services.AddSingleton(new SerpApiOptions(builder.Configuration["SerpApi:Key"]!.Trim()));
    builder.Services.AddHttpClient<SerpApiPriceProvider>(client =>
    {
        client.BaseAddress = new Uri("https://serpapi.com/");
        client.Timeout = TimeSpan.FromSeconds(15);
    });
    builder.Services.AddSingleton(TimeProvider.System);
    builder.Services.AddScoped<IApiUsageService, ApiUsageService>();
    builder.Services.AddScoped<ISearchCacheService>(sp => new SearchCacheService(
        sp.GetRequiredService<AppDbContext>(),
        sp.GetRequiredService<TimeProvider>(),
        TimeSpan.FromHours(cacheHours)));
    builder.Services.AddScoped<IFlightPriceProvider>(sp => new FallbackPriceProvider(
        sp.GetRequiredService<SerpApiPriceProvider>(),
        sp.GetRequiredService<SimulatedPriceProvider>(),
        sp.GetRequiredService<IApiUsageService>(),
        sp.GetRequiredService<ISearchCacheService>(),
        monthlyLimit,
        sp.GetRequiredService<ILogger<FallbackPriceProvider>>()));
}
else
{
    builder.Services.AddSingleton<IFlightPriceProvider>(sp => sp.GetRequiredService<SimulatedPriceProvider>());
}

// Fiyat alarmı kontrolü: Alerts:Provider = "Simulated" (varsayılan) ya da "SerpApi" (yalnızca arama önbelleği;
// hiçbir durumda SerpApi'ye istek atmaz). Alerts:IntervalHours varsayılan 24.
var alertIntervalHours = builder.Configuration.GetValue<double?>("Alerts:IntervalHours") ?? 24;
if (!(alertIntervalHours > 0))
    alertIntervalHours = 24;
var alertProvider = builder.Configuration["Alerts:Provider"];
var alertCacheOnly = string.Equals(alertProvider, "SerpApi", StringComparison.OrdinalIgnoreCase);
if (!alertCacheOnly && !string.IsNullOrWhiteSpace(alertProvider)
    && !string.Equals(alertProvider, "Simulated", StringComparison.OrdinalIgnoreCase))
{
    using var alertLoggerFactory = LoggerFactory.Create(b => b.AddConsole());
    alertLoggerFactory.CreateLogger("Alarm")
        .LogWarning("Bilinmeyen Alerts:Provider değeri '{Provider}'; simüle sağlayıcı kullanılıyor.", alertProvider);
}
builder.Services.AddSingleton(new AlertOptions(
    // En az 1 dakika, en çok 30 gün.
    TimeSpan.FromHours(Math.Clamp(alertIntervalHours, 1.0 / 60, 720)),
    alertCacheOnly,
    TimeSpan.FromHours(Math.Max(0, builder.Configuration.GetValue<double?>("Flights:CacheHours") ?? 24))));
builder.Services.AddScoped<AlertPriceSource>();
builder.Services.AddScoped<AlertCheckService>();
builder.Services.AddHostedService<AlertCheckBackgroundService>();

// Bağlantı dizesi User Secrets'tan (ConnectionStrings:Default) okunur; dosyaya yazılmaz.
var connectionString = builder.Configuration.GetConnectionString("Default");
builder.Services.AddDbContext<AppDbContext>(options =>
    options.UseNpgsql(connectionString, npgsql => npgsql.MigrationsAssembly("UcusTakip.Data")));

// Identity çekirdeği: benzersiz e-posta, parola en az 6 karakter + 1 rakam.
builder.Services.AddIdentityCore<ApplicationUser>(IdentitySetup.Configure)
    .AddRoles<IdentityRole<int>>()
    .AddErrorDescriber<TurkishIdentityErrorDescriber>()
    .AddEntityFrameworkStores<AppDbContext>();

// Kişisel uçuş listesi ve fiyat alarmları (UcusTakip.Data, web ile ortak).
builder.Services.AddUserFlights();
builder.Services.AddPriceAlerts();

// JWT kimlik doğrulaması. Jwt:Key yoksa API çökmez; auth endpoint'leri 503 döner.
JwtSettings jwtSettings;
using (var startupLoggerFactory = LoggerFactory.Create(b => b.AddConsole()))
{
    jwtSettings = JwtSettings.FromConfiguration(builder.Configuration, startupLoggerFactory.CreateLogger("Jwt"));
}
builder.Services.AddSingleton(jwtSettings);
builder.Services.AddSingleton<JwtTokenService>();
builder.Services
    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.MapInboundClaims = false;
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidIssuer = jwtSettings.Issuer,
            ValidateAudience = true,
            ValidAudience = jwtSettings.Audience,
            ValidateIssuerSigningKey = true,
            IssuerSigningKey = jwtSettings.SigningKey,
            ValidateLifetime = true,
            ClockSkew = TimeSpan.FromMinutes(1),
            NameClaimType = "email",
            RoleClaimType = "role"
        };
        // Kullanıcı verisi endpoint'lerinde 401 de { "error": ... } biçiminde döner.
        string[] jsonChallengePaths = ["/api/userflights", "/api/pricealerts", "/api/notifications", "/api/admin"];
        options.Events = new JwtBearerEvents
        {
            OnChallenge = async context =>
            {
                if (!jsonChallengePaths.Any(path => context.Request.Path.StartsWithSegments(path)))
                    return;
                context.HandleResponse();
                context.Response.StatusCode = StatusCodes.Status401Unauthorized;
                context.Response.Headers.WWWAuthenticate = JwtBearerDefaults.AuthenticationScheme;
                await context.Response.WriteAsJsonAsync(new { error = "Bu işlem için giriş yapmalısınız." });
            }
        };
    });
builder.Services.AddAuthorization();

if (builder.Environment.IsDevelopment())
{
    builder.Services.AddCors(options => options.AddPolicy("FlutterLocal", policy => policy
        .WithOrigins("http://localhost:7357")
        .WithMethods("GET", "POST", "DELETE")
        .WithHeaders("Authorization", "Content-Type")
        .WithExposedHeaders("Retry-After")));
}

var app = builder.Build();

// Başlangıçta rolleri ve (tanımlıysa) yönetici hesabını oluştur. Veritabanına ulaşılamazsa API çökmez.
using (var scope = app.Services.CreateScope())
{
    var logger = scope.ServiceProvider.GetRequiredService<ILoggerFactory>().CreateLogger("VeritabaniBaslangic");
    try
    {
        using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(10));
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();

        if (!await db.Database.CanConnectAsync(cts.Token))
        {
            logger.LogWarning("Veritabanına bağlanılamadı; rol oluşturma atlandı. API veritabanı olmadan çalışmaya devam ediyor.");
        }
        else
        {
            var roleManager = scope.ServiceProvider.GetRequiredService<RoleManager<IdentityRole<int>>>();
            foreach (var roleName in new[] { IdentitySetup.AdminRole, IdentitySetup.UserRole })
            {
                if (!await roleManager.RoleExistsAsync(roleName))
                {
                    await roleManager.CreateAsync(new IdentityRole<int>(roleName));
                }
            }

            // Yönetici hesabı: Admin:Email ve Admin:Password tanımlıysa ve kullanıcı yoksa oluştur.
            var adminEmail = builder.Configuration["Admin:Email"];
            var adminPassword = builder.Configuration["Admin:Password"];
            if (!string.IsNullOrWhiteSpace(adminEmail) && !string.IsNullOrEmpty(adminPassword))
            {
                var userManager = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
                if (await userManager.FindByEmailAsync(adminEmail.Trim()) is null)
                {
                    var admin = new ApplicationUser
                    {
                        UserName = adminEmail.Trim(),
                        Email = adminEmail.Trim(),
                        EmailConfirmed = true
                    };
                    var created = await userManager.CreateAsync(admin, adminPassword);
                    if (created.Succeeded)
                    {
                        await userManager.AddToRoleAsync(admin, IdentitySetup.AdminRole);
                        logger.LogInformation("Yönetici hesabı oluşturuldu: {Email}", admin.Email);
                    }
                    else
                    {
                        logger.LogWarning("Yönetici hesabı oluşturulamadı: {Errors}",
                            string.Join(" | ", created.Errors.Select(e => e.Code)));
                    }
                }
            }
        }
    }
    catch (Exception ex)
    {
        logger.LogWarning(ex, "Veritabanı başlangıç işlemi başarısız oldu (bağlantı dizesi eksik, veritabanı kapalı ya da migration uygulanmamış olabilir); API çalışmaya devam ediyor.");
    }
}

// Configure the HTTP request pipeline.
if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
    app.UseSwagger();
    app.UseSwaggerUI();
    app.UseCors("FlutterLocal");
}

app.UseHttpsRedirection();

// Jwt:Key yoksa kimlik doğrulama endpoint'leri 503 döner (arama endpoint'i etkilenmez).
if (!jwtSettings.IsConfigured)
{
    app.Use(async (context, next) =>
    {
        if (context.Request.Path.StartsWithSegments("/api/auth"))
        {
            context.Response.StatusCode = StatusCodes.Status503ServiceUnavailable;
            await context.Response.WriteAsJsonAsync(new { error = "Kimlik doğrulama yapılandırılmamış." });
            return;
        }
        await next();
    });
}

app.UseAuthentication();
app.UseAuthorization();

app.MapControllers();

app.Run();

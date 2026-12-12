using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace UcusTakip.Data.Migrations
{
    /// <inheritdoc />
    public partial class FiyatAlarmiAlanlari : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "FlightNumber",
                table: "PriceHistory",
                type: "character varying(10)",
                maxLength: 10,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<string>(
                name: "Source",
                table: "PriceHistory",
                type: "character varying(20)",
                maxLength: 20,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<int>(
                name: "FlightId",
                table: "PriceAlerts",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<DateTime>(
                name: "TriggeredAt",
                table: "PriceAlerts",
                type: "timestamp with time zone",
                nullable: true);

            migrationBuilder.CreateIndex(
                name: "IX_PriceAlerts_UserId_FlightId",
                table: "PriceAlerts",
                columns: new[] { "UserId", "FlightId" },
                unique: true,
                filter: "\"IsActive\" AND \"FlightId\" IS NOT NULL");

            migrationBuilder.AddForeignKey(
                name: "FK_PriceAlerts_UserFlights_UserId_FlightId",
                table: "PriceAlerts",
                columns: new[] { "UserId", "FlightId" },
                principalTable: "UserFlights",
                principalColumns: new[] { "UserId", "FlightId" },
                onDelete: ReferentialAction.Cascade);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "FK_PriceAlerts_UserFlights_UserId_FlightId",
                table: "PriceAlerts");

            migrationBuilder.DropIndex(
                name: "IX_PriceAlerts_UserId_FlightId",
                table: "PriceAlerts");

            migrationBuilder.DropColumn(
                name: "FlightNumber",
                table: "PriceHistory");

            migrationBuilder.DropColumn(
                name: "Source",
                table: "PriceHistory");

            migrationBuilder.DropColumn(
                name: "FlightId",
                table: "PriceAlerts");

            migrationBuilder.DropColumn(
                name: "TriggeredAt",
                table: "PriceAlerts");
        }
    }
}
